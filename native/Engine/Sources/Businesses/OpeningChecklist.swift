import Foundation
import GameCore
import Countries
import Finance

public enum OpeningChecklist {
    public struct Item: Equatable, Identifiable {
        public var id: String
        public var title: String
        public var isDone: Bool
        public var detail: String
        public var cost: Double = 0
    }

    static func equipmentCost(_ e: EquipmentSpec, _ co: Company, _ w: World) -> Double { CompanySetup.equipmentPrice(e, company: co, w) }

    static func cheapestPremisesCost(_ co: Company, _ bd: Trade, _ w: World) -> Double? {
        let costs = CompanySetup.listings(for: co, bd, w).compactMap { l in CompanySetup.premisesTerms(co, l, catalog: w.catalog, world: w).map { $0.deposit + $0.fitOut } }
        return costs.min()
    }

    public static func missingCash(_ co: Company, _ bd: Trade, _ w: World) -> Double {
        max(0, items(co, bd, w).filter { !$0.isDone }.reduce(0) { $0 + $1.cost } - max(0, w.state.cash))
    }

    public static func initialStockCost(_ co: Company, _ bd: Trade, _ w: World) -> Double {
        jsRound(GoodsFlow.openingValue(co, bd, w) * openingStockPremium)
    }

    static let openingStockPremium = 1.1

    public static func openingStockShare(_ co: Company) -> Double {
        let v = co.value(CompanyKey.flags)["stockShare"]
        return v.isNull ? 1 : clamp(v.double, 0, 1)
    }
    public static func openingStockCost(_ co: Company, _ bd: Trade, _ w: World) -> Double {
        if bd.id == CarDealer.tradeID { return 0 }
        return jsRound(initialStockCost(co, bd, w) * openingStockShare(co))
    }

    public static func items(_ co: Company, _ bd: Trade, _ w: World) -> [Item] {
        var out: [Item] = []
        let country = w.country(co)
        for d in Documents.needed(co, bd, w) {
            guard let dd = Documents.definition(d, country: country, tables: w.catalog.tables) else { continue }
            let st = co.value(CompanyKey.documents)[d]
            let ok = st["st"].string == "ok"
            let fee = Documents.cost(d, company: co, bd, w)
            out.append(Item(id: "doc:\(d)", title: dd.name, isDone: ok,
                            detail: st["st"].string == "applied" ? "In progress" : (fee > 0 ? "Fee \(w.currency(co).amount(fee))" : "Free"), cost: st["st"].string == "ok" || st["st"].string == "applied" ? 0 : fee))
        }
        if !["rent", "fin", "energy"].contains(bd.family) {
            if let kind = bd.premisesKind, kind != "none", kind != "home" {
                let m2 = w.state.premises(of: co).squareMetres
                let cheapest = m2 > 0 ? nil : cheapestPremisesCost(co, bd, w)
                out.append(Item(id: "prem", title: "Premises", isDone: m2 > 0, detail: m2 > 0 ? "\(Int(m2)) m²" : (cheapest.map { "From \(w.currency(co).amount($0)) up front" } ?? "Not chosen"), cost: cheapest ?? 0))
            }
            for e in bd.equipment where e.isRequired {
                let done = CapacityModel.equipmentCount(w.state, co, e) >= 1
                let price = done ? 0.0 : equipmentCost(e, co, w)
                out.append(Item(id: "eq:\(e.id)", title: e.name, isDone: done, detail: done ? "" : "From \(w.currency(co).amount(price))", cost: price))
            }
        }
        if FarmFactory.handles(bd.id) {
            let missing = FarmFactory.missingRecipes(w.state, co)
            let cost = FarmFactory.lineCost(w.state, co)
            out.append(Item(id: "line", title: "Production line", isDone: missing.isEmpty, detail: missing.isEmpty ? "" : "From \(w.currency(co).amount(cost))", cost: cost))
        }
        out += RentalFinance.checklist(co, bd, w)
        out += SpecialFamilies.checklist(co, bd, w)
        let asksSteps: Bool = co.value(CompanyKey.flags)[newStepsKey].double != 0
        if let need = CompanySetup.minimumTeam(co, bd) {
            let have: Int = w.state.staff(of: co).filter { $0.role == need.role }.count
            let role: String = (w.catalog.tables.roles[need.role]?.name ?? need.role).lowercased()
            let done: Bool = !asksSteps || have >= need.count
            out.append(Item(id: "team", title: "Team", isDone: done,
                            detail: !asksSteps ? "Ready" : need.count == 0 ? "You cover it" : (done ? "\(have) hired as \(role)" : "\(need.count - have) more as \(role)")))
        }
        let stock = openingStockCost(co, bd, w)
        if stock > 0 {
            let ordered: Bool = stockOrdered(co)
            let money: String = w.currency(co).amount(stock)
            let done: Bool = ordered || (!asksSteps && w.state.cash >= stock)
            out.append(Item(id: "stock", title: "First stock", isDone: done,
                            detail: ordered ? "Ordered" : done ? "Ready" : (w.state.cash >= stock ? "\(money) to order" : "Needs \(money) in the company"),
                            cost: done ? 0 : stock))
        }
        return out
    }

    static let newStepsKey = "steps2"
    public static let doorsKey = "doors"

    public static func premisesPapers(_ co: Company, _ bd: Trade, _ w: World) -> [String] {
        guard !["rent", "fin", "energy"].contains(bd.family), let kind = bd.premisesKind, kind != "none", kind != "home" else { return [] }
        return Documents.needed(co, bd, w).filter { $0 == "fire_safety" }
    }

    public static func applyPremisesPapers(_ s: inout GameState, companyID: Int, data: GameData) {
        guard let i = s.companyIndex(companyID), s.companies[i].value(CompanyKey.flags)[doorsKey].double != 0,
              let bd = data.catalog[s.companies[i].type], s.premises(of: s.companies[i]).squareMetres > 0 else { return }
        for doc in premisesPapers(s.companies[i], bd, World(state: s, data: data)) {
            _ = Documents.applySigned(doc, companyID: companyID, state: &s, data: data)
        }
    }
    static let stockOrderedKey = "stockIn"

    static func stockOrdered(_ co: Company) -> Bool { co.inventory > 0 || co.value(CompanyKey.flags)[stockOrderedKey].double != 0 }

    @discardableResult
    public static func orderStock(_ s: inout GameState, companyIndex i: Int, data: GameData) -> Bool {
        let co = s.companies[i]
        guard co.status == .setup, let bd = data.catalog[co.type] else { return false }
        let stock = openingStockCost(co, bd, World(state: s, data: data))
        guard stock > 0, !stockOrdered(co), s.cash >= stock else { return false }
        s.companies[i].inventory += data.marketPurchasing?.buyOpeningGoods(&s, businessID: co.id, data: data) ?? 0
        var flags = s.companies[i].value(CompanyKey.flags)
        if flags.isNull { flags = .object([:]) }
        flags[stockOrderedKey] = .number(1)
        s.companies[i].set(CompanyKey.flags, flags)
        return true
    }

    public enum OpenResult: Equatable { case ok, missing, needsStockCash(Double) }

    @discardableResult
    public static func open(_ s: inout GameState, companyIndex i: Int, data: GameData) -> OpenResult {
        let co = s.companies[i]
        guard let bd = data.catalog[co.type] else { return .missing }
        let w = World(state: s, data: data)
        let pending: [Item] = items(co, bd, w).filter { !$0.isDone }
        if let first = pending.first {
            if pending.count == 1 && first.id == "stock" && s.cash < first.cost { return .needsStockCash(first.cost) }
            return .missing
        }
        if bd.family == "venue" && bd.hasTrait("sub") {
            var fm = co.value(CompanyKey.tradeModel); fm["memb"] = .number(bd.normalDemand * 0.18 * (w.city(co)?.demand ?? 1)); s.companies[i].set(CompanyKey.tradeModel, fm)
        }
        if co.value(CompanyKey.flags)[newStepsKey].double == 0 && !stockOrdered(co) && openingStockCost(co, bd, w) > 0 {
            s.companies[i].inventory += data.marketPurchasing?.buyOpeningGoods(&s, businessID: co.id, data: data) ?? 0
        }
        var flags: [String: JSONValue] = s.companies[i].value(CompanyKey.flags).object
        flags[newStepsKey] = nil
        flags[stockOrderedKey] = nil
        flags[doorsKey] = nil
        s.companies[i].set(CompanyKey.flags, .object(flags))
        s.companies[i].status = .open
        s.companies[i].openedWeek = s.week
        ItemHooks.opening(&s, companyID: co.id, data: data)
        s.note("\(s.companies[i].name) is open for business.", tone: "good", companyID: co.id)
        return .ok
    }

    @discardableResult
    public static func tryAutoOpen(_ s: inout GameState, companyIndex i: Int, data: GameData) -> Bool {
        guard s.companies[i].status == .setup, s.companies[i].value(CompanyKey.flags)[doorsKey].double == 0,
              let bd = data.catalog[s.companies[i].type] else { return false }
        let w = World(state: s, data: data)
        if items(s.companies[i], bd, w).contains(where: { !$0.isDone }) { return false }
        return open(&s, companyIndex: i, data: data) == .ok
    }
}
