import Foundation
import GameCore
import Countries
import Finance

public enum SpecialFamilies {
    public static func handles(_ bd: Trade) -> Bool {
        bd.family == "energy" || bd.family == "club" || bd.id == "salmon" || bd.id == StartupModel.tradeID
    }

    public static let retiredTrades: Set<String> = ["bank", "insco", "fund", "casino", "club"]
    public static func isRetired(_ bd: Trade) -> Bool { retiredTrades.contains(bd.id) }

    public static func isStartable(_ bd: Trade) -> Bool {
        CompanyWeek.isSupported(bd) && bd.family != "club" && bd.id != StartupModel.tradeID && !isRetired(bd)
    }

    static func week(_ s: inout GameState, _ i: Int, _ bd: Trade, _ data: GameData) -> CompanyWeek.WeekContext {
        switch bd.family {
        case "club": return FootballModel.context(&s, i, bd, data)
        case _ where bd.id == StartupModel.tradeID: return StartupModel.context(&s, i, bd, data)
        case "energy": return bd.hasTrait("power") ? EnergyModel.powerContext(&s, i, bd, data) : EnergyModel.oilContext(&s, i, bd, data)
        default: return SalmonModel.context(&s, i, bd, data)
        }
    }

    static func checklist(_ co: Company, _ bd: Trade, _ w: World) -> [OpeningChecklist.Item] {
        if bd.hasTrait("power") {
            let n = co.value(CompanyKey.equipment)["turb"]["n"].double
            return [OpeningChecklist.Item(id: "mw", title: "Order at least 1 MW of generation capacity (Equipment)", isDone: n >= 1, detail: "")]
        }
        if bd.id == "salmon" {
            let need = SalmonModel.firstStockingCash(bd)
            return [OpeningChecklist.Item(id: "cash", title: "Cash for first smolt stocking (about \(w.currency(co).short(jsRound(need))))", isDone: co.cash > need, detail: "")]
        }
        return []
    }

    static func afterBuy(_ s: inout GameState, companyIndex i: Int, _ bd: Trade, equipmentID: String, quantity: Double) {
        EnergyModel.afterBuy(&s, i, bd, equipmentID: equipmentID, quantity: quantity)
    }

    public static func applyEventEffect(_ s: inout GameState, companyIndex i: Int, _ bd: Trade, fx: JSONValue) {
        if bd.id == "salmon" { SalmonModel.applyIllness(&s, companyIndex: i, amount: fx["ill"].double) }
    }

    static func qualityTarget(_ co: Company, _ bd: Trade) -> Double? {
        bd.family == "club" ? clamp(co.value(CompanyKey.tradeModel)["s"].isNull ? 50 : co.value(CompanyKey.tradeModel)["s"].double, 5, 99) : nil
    }

    static func extraStartupBuffer(_ bd: Trade, size: Double, country: Country) -> Double {
        bd.id == "salmon" ? SalmonModel.startupBuffer(bd, size: size, country: country) : 0
    }

    public static func weeklyAfter(_ s: inout GameState, data: GameData, context fc: FinanceContext) {
        EnergyModel.weeklyAfter(&s, data: data)
    }

    public static func blankCompany(_ s: inout GameState, tradeID: String, country: Country, cityID: String, name: String, size: Double, data: GameData) -> Int? {
        guard let bd = data.catalog[tradeID] else { return nil }
        var co = Company(raw: [:])
        co.id = s.makeID()
        co.type = tradeID; co.countryCode = country.code
        co.name = name
        co.cityID = cityID; co.size = size; co.status = .setup
        co.foundedWeek = s.week; co.openedWeek = nil; co.ownership = 100
        co.set(CompanyKey.shareholders, .array([])); co.set(CompanyKey.documents, .object([:])); co.set(CompanyKey.equipment, .object([:])); co.set(CompanyKey.vehicles, .array([])); co.set(CompanyKey.leasedEquipment, .object([:]))
        co.set("staff", .array([])); co.set("mgrWage", 0); co.set("mgrBonus", 0)
        co.set(CompanyKey.authority, Budget.initialAuth)
        co.set(CompanyKey.region, 0); co.set(CompanyKey.marketing, .object([:])); co.awareness = 25
        co.set(CompanyKey.knobs, .object([:]))
        co.priceLevel = 0; co.ownerHours = 0; co.reputation = 45; co.quality = 45; co.ownerSkill = 40
        co.set(CompanyKey.stockPolicy, 1); co.set("bid", 1); co.set(CompanyKey.premises, .null); co.set("recv", .array([]))
        co.set("pay", .object(["wages": 0, "other": 0, "tax": 0, "rent": 0])); co.inventory = 0
        co.books = Books(); co.set("hist", .array([])); co.set(CompanyKey.modifiers, .array([])); co.set(CompanyKey.transactions, .array([]))
        co.set(CompanyKey.insurance, .object([:])); co.set(CompanyKey.flags, .object([:])); co.set(CompanyKey.tradeModel, .object([:]))
        co.set("lossCarry", 0); co.set("capital", 0); co.set("inj", 0)
        co.set("unitsW", 0); co.set("mgrQ", 0); co.set("eqc", 1); co.set("books", 0.5); co.set("group", 0)
        _ = bd
        s.companies.append(co)
        s.mirrorCash()
        return co.id
    }
}
