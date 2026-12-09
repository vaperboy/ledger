import Foundation
import GameCore
import Countries
import Finance
import Businesses

public struct SupplyChange: Equatable, Sendable {
    public var input: String
    public var to: SupplierSwitch
    public init(input: String, to: SupplierSwitch) { self.input = input; self.to = to }
}

public struct SupplyOfferRow: Identifiable, Equatable, Sendable {
    public var id: String
    public var name: String
    public var detail: String
    public var reliability: String
    public var trust: Double?
    public var source: String
    public var lead: String
    public var weekly: Double?
    public var weeklyVsNow: Double?
    public var isCurrent: Bool
    public var blocked: String?
    public var change: SupplyChange?
    public var owner: String = ""
    public var ownerCode: String = ""
    public var logoID: String = ""
    public var tradeID: String = ""
    public var city: String = ""
    public var staff: Int = 0
    public var priceLevel: String = ""
    public var fit: SupplyFit = .fine
    public var isNone: Bool = false
    public var isOwn: Bool = false
    public var companyID: Int? = nil
    public var backdropID: String = ""
    public var persona: Persona? = nil
}

public struct SupplyRow: Identifiable, Equatable, Sendable {
    public var id: String
    public var group: String
    public var title: String
    public var kind: String
    public var scale: String
    public var current: String
    public var reliability: String
    public var weekly: Double?
    public var weeklyBefore: Double?
    public var note: String?
    public var governed: String?
    public var offers: [SupplyOfferRow]
    public var need: Int = 1
    public var input: String? = nil
    public var isGoods: Bool = false
    public var canSwitch: Bool { offers.contains { !$0.isCurrent && $0.blocked == nil && $0.change != nil } }
    public var now: SupplyOfferRow? { offers.first { $0.isCurrent } }
}

public struct SupplyGroup: Identifiable, Equatable, Sendable {
    public var id: String { name }
    public var name: String
    public var rows: [SupplyRow]
}

public extension GameEngine {
    func supplyLines(companyID: Int) -> [SupplyGroup] {
        guard let co = state.company(companyID), co.status.isLive, let bd = data.catalog[co.type]  else { return [] }
        let inputs = supplierInputs(companyID: companyID)
        let sold = salesItems(companyID: companyID)
        let sellsProducts = sold.isEmpty || sold.contains { !$0.isService }
        var rows: [SupplyRow] = []
        var used = Set<String>()
        for line in SupplyCatalogue.lines(co, bd) where !line.automatic && (!line.isStock || sellsProducts) {
            let input = line.input.flatMap { id in inputs.first { $0.id == id } }
            let own = inputs.first { $0.id == line.id && $0.id != line.input }
            if let i = input { used.insert(i.id) }
            if let o = own { used.insert(o.id) }
            rows.append(supplyRow(co, bd, line, input, own))
        }
        for i in inputs where !used.contains(i.id) { rows.append(supplyRowForInput(co, bd, i)) }
        var order = SupplyCatalogue.groups
        for r in rows where !order.contains(r.group) { order.append(r.group) }
        return order.compactMap { g in
            let rs = rows.filter { $0.group == g }
            return rs.isEmpty ? nil : SupplyGroup(name: g, rows: rs)
        }
    }

    @discardableResult
    mutating func chooseSupply(companyID: Int, change: SupplyChange) -> SupplierSwitchResult {
        if let co = state.company(companyID), let bd = data.catalog[co.type] {
            for l in SupplyCatalogue.lines(co, bd) where l.id == change.input || l.input == change.input {
                if PlayerSupply.contract(state, buyer: companyID, line: l.id) != nil { update { s, _, _ in PlayerSupply.end(&s, buyer: companyID, line: l.id) } }
            }
        }
        return switchSupplier(companyID: companyID, input: change.input, to: change.to)
    }

    private func supplyLeadWord(_ days: Int) -> String { days <= 0 ? "Continuous" : days == 1 ? "Next day" : "\(days) days" }
    private func supplyOwnShare(_ o: SupplierOption) -> Int? {
        guard o.reliability.contains("% delivered") else { return nil }
        return o.reliability.split(separator: "%").first.flatMap { Int($0) } ?? 100
    }
    private func supplyOwnReliability(_ o: SupplierOption) -> String {
        guard let n = supplyOwnShare(o) else { return "Not yet tested" }
        return n >= 95 ? "Dependable" : n >= 80 ? "Steady" : "Patchy"
    }
    private func supplyPriceLevel(_ factor: Double) -> String { factor < 0.97 ? "Cheaper" : factor > 1.03 ? "Dearer" : "Usual price" }
    private func supplyCostIndex(_ co: Company) -> Double { World(state: state, data: data).country(co).costIndex }

    public func openMarketTrader(_ co: Company, line: String) -> Persona {
        let country = data.countries.resolve(co.countryCode, orHome: state.homeCountryCode)
        return Personas.person("\(state.seed):market:\(country.code):\(line)", country: country, family: "prod", trade: "Wholesale")
    }

    private func noSupplierRow(_ co: Company, line: String, current: Bool, lead: String, weekly: Double?, change: SupplyChange?) -> SupplyOfferRow {
        let trader = openMarketTrader(co, line: line)
        var row = SupplyOfferRow(id: "none", name: "No supplier yet", detail: "Open market price from \(trader.company)", reliability: "Dependable", trust: nil, source: "Market", lead: lead,
                                 weekly: weekly, weeklyVsNow: nil, isCurrent: current, blocked: nil, change: change)
        row.isNone = true
        row.owner = trader.name
        row.persona = trader
        row.priceLevel = supplyPriceLevel(1)
        return row
    }

    private func ownRows(_ co: Company, _ k: SupplierInput, line: String, lead: String, marketWeekly: Double?, shownNow: Double?) -> [SupplyOfferRow] {
        k.options.filter { $0.kind == .ownCompany || ($0.kind == .businessCustomer && $0.isCurrent) }.map { (o: SupplierOption) -> SupplyOfferRow in
            var w: Double?
            if let m = marketWeekly { w = m * (o.priceFactor ?? 1) }
            var vs: Double?
            if let w, let n = shownNow { vs = w - n }
            let share: Int? = supplyOwnShare(o)
            var row = SupplyOfferRow(id: o.id, name: o.name, detail: o.subtitle, reliability: supplyOwnReliability(o), trust: share.map { Double($0) / 100 },
                                     source: o.kind == .ownCompany ? "Yours" : "Player", lead: lead, weekly: w, weeklyVsNow: vs, isCurrent: o.isCurrent, blocked: o.blocked,
                                     change: SupplyChange(input: k.id, to: o.change))
            row.isOwn = o.kind == .ownCompany
            row.priceLevel = supplyPriceLevel(o.priceFactor ?? 1)
            if case .ownCompany(let sid, _) = o.change, let sp = state.company(sid) {
                row.companyID = sid
                row.logoID = companyLogoID(companyID: sid)
                row.backdropID = companyBackdrop(companyID: sid)
                row.tradeID = sp.type
                row.city = data.countries.resolve(sp.countryCode, orHome: state.homeCountryCode).city(sp.cityID)?.name ?? ""
                row.staff = state.staff(of: sp).count
            }
            if let n = share { row.fit = n >= 95 ? .fine : n >= 80 ? .mayFallShort : .cannot }
            return row
        }
    }

    private func supplyRow(_ co: Company, _ bd: Trade, _ line: SupplyCatalogue.Line, _ input: SupplierInput?, _ ownInput: SupplierInput?) -> SupplyRow {
        let need = SupplyCatalogue.needUnits(co, bd, line: line.id, costIndex: supplyCostIndex(co))
        let spend = SupplyCatalogue.weeklySpend(co, line: line.id)
        var weekly = spend?.now, before = spend?.before
        if (weekly ?? 0) <= 0, let y = (input ?? ownInput)?.yearlySpend, y > 0 { weekly = y / 52; before = nil }
        var kindInput: SupplierInput? = ownInput
        if kindInput == nil, let i = input, IntercompanySupply.kind(i.id) != nil { kindInput = i }
        let linked = kindInput?.current.map { $0.kind == .ownCompany || $0.kind == .businessCustomer } ?? false
        let contract = linked ? nil : SupplyCatalogue.contractOffer(state, co, line: line)
        let nowPF = linked ? (kindInput?.current?.priceFactor ?? 1) : (contract?.priceFactor ?? 1)
        let marketWeekly = weekly.map { $0 / max(0.01, nowPF) }
        let shownNow: Double? = marketWeekly.map { $0 * nowPF }
        let lead = supplyLeadWord(line.leadDays)
        var offers: [SupplyOfferRow] = []
        let noneChange = kindInput.map { SupplyChange(input: $0.id, to: .outside) }
        offers.append(noSupplierRow(co, line: line.id, current: !linked && contract == nil, lead: lead, weekly: marketWeekly, change: noneChange))
        if let c = contract {
            var row = SupplyOfferRow(id: c.id, name: c.name, detail: c.owner + (c.relationshipWord.map { " · " + $0 } ?? ""), reliability: SupplyCatalogue.reliabilityWord(c.reliability),
                                     trust: c.reliability, source: "Player", lead: supplyLeadWord(c.leadDays), weekly: shownNow, weeklyVsNow: nil, isCurrent: true, blocked: nil, change: nil)
            row.priceLevel = supplyPriceLevel(c.priceFactor)
            offers.append(row)
        }
        if let k = kindInput { offers += ownRows(co, k, line: line.id, lead: lead, marketWeekly: marketWeekly, shownNow: shownNow) }
        let now = offers.first { $0.isCurrent } ?? offers.first
        var note: String?
        if SupplyCatalogue.missedRecently(state, co, line: line) { note = "A delivery was missed recently, so fewer customers were served." }
        return SupplyRow(id: line.id, group: line.group, title: line.kind, kind: line.name, scale: Self.supplyScale(line), current: now?.name ?? "",
                         reliability: now?.reliability ?? "Steady", weekly: shownNow ?? weekly, weeklyBefore: before, note: note,
                         governed: input?.governedBy ?? ownInput?.governedBy, offers: offers, need: need, input: line.input, isGoods: line.group == "Stock" && line.isCogs)
    }

    private func supplyRowForInput(_ co: Company, _ bd: Trade, _ i: SupplierInput) -> SupplyRow {
        let spec = SupplyMap.line(i.id)
        let need = SupplyCatalogue.needUnits(co, bd, line: i.id, costIndex: supplyCostIndex(co))
        let weekly: Double? = i.yearlySpend.map { $0 / 52 }
        var offers: [SupplyOfferRow] = []
        let lead: String = supplyLeadWord(spec?.lead ?? 1)
        if let usual = i.options.first(where: { $0.kind == .outside }) {
            offers.append(noSupplierRow(co, line: i.id, current: usual.isCurrent, lead: lead, weekly: weekly, change: SupplyChange(input: i.id, to: .outside)))
        }
        offers += ownRows(co, i, line: i.id, lead: lead, marketWeekly: weekly, shownNow: weekly)
        let now = offers.first { $0.isCurrent } ?? offers.first
        return SupplyRow(id: i.id, group: spec?.group ?? "Services", title: i.title, kind: SupplyMap.need(bd.id, line: i.id)?.label ?? i.title, scale: i.what, current: now?.name ?? "",
                         reliability: now?.reliability ?? "Steady", weekly: weekly, weeklyBefore: nil,
                         note: nil, governed: i.governedBy, offers: offers, need: need, input: i.id,
                         isGoods: spec.map { $0.group == "Stock" && $0.category == "cogs" } ?? false)
    }

    private static func supplyScale(_ line: SupplyCatalogue.Line) -> String {
        line.isCogs ? "Follows what you sell" : line.variable ? "Follows how busy the place is" : "Follows the size of the place"
    }
}
