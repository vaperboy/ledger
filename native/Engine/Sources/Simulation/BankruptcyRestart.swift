import Countries
import Foundation
import GameCore
import Businesses
import Employees
import Finance

public struct BankruptcyCause: Equatable, Sendable, Identifiable {
    public var id: String
    public var text: String
    public var weight: Double
}

public enum BankruptcyRestart {
    public static let keptStateKeys = ["lvl", "logos"]
    public static let causeLimit = 3

    public static func causes(_ s: GameState) -> [BankruptcyCause] {
        var found: [BankruptcyCause] = []
        func add(_ id: String, _ text: String, _ weight: Double) { if weight > 0 { found.append(BankruptcyCause(id: id, text: text, weight: weight)) } }

        let shops = s.companies
        let idle = shops.map { OwnerAttention.idleWeeks($0, week: s.week) }.max() ?? 0
        add("idle", "Nobody ran the shop, so customers drifted away.", idle >= 3 && shops.contains { $0.managerID == nil } ? min(1, Double(idle) / 10) : 0)

        let loans = s.loans.reduce(0) { $0 + $1.balance } + s.contractDebt
        let ownedAssets = shops.reduce(0) { $0 + CompanyFigures.assets($1, in: s) }
        add("debt", "Loans were bigger than the business could carry.", loans > 0 ? min(1, loans / max(1, loans + ownedAssets)) * (loans > ownedAssets ? 1 : 0.5) : 0)

        let tax = shops.reduce(0) { $0 + (s.bills.owed("tax", by: $1.id)) }
        add("tax", "Tax was left unpaid.", tax > 0 ? min(1, tax / max(1, loans + tax)) + 0.2 : 0)

        var wageShare = 0.0
        var priceFar = 0.0
        var lostShare = 0.0
        for co in shops {
            let weeklyWages = s.staff(of: co).reduce(0) { $0 + $1.monthlyWage } * 12 / 52
            let revenue = max(1, co.lastWeekRevenue)
            wageShare = max(wageShare, weeklyWages / revenue)
            priceFar = max(priceFar, co.priceLevel + SalesItems.priceLevelEquivalent(co))
            let last = co.value("dlast")
            let sold = last["u"].double, lost = last["lost"].double
            if sold + lost > 0 { lostShare = max(lostShare, lost / (sold + lost)) }
        }
        add("wages", "Wages were too high for what the shop sold.", wageShare > 0.6 ? min(1, wageShare / 2) : 0)
        add("price", "Prices were far above the market.", priceFar >= 1.5 ? min(1, priceFar / 3) : 0)
        add("stock", "Shelves were often empty, so customers left unserved.", lostShare > 0.2 ? lostShare : 0)
        add("spending", "Spending ran ahead of what came in.", 0.05)

        return Array(found.sorted { $0.weight != $1.weight ? $0.weight > $1.weight : $0.id < $1.id }.prefix(causeLimit))
    }

    public static func restart(from old: GameEngine, tutorial: Bool = true) throws -> GameEngine {
        let s = old.state
        let first = s.companies.first
        var e = try GameEngine.newGame(countryCode: s.homeCountryCode, playerName: s.player.name, cityID: s.player.cityID.isEmpty ? nil : s.player.cityID,
                                       story: old.lifeStory, tradeID: old.lifeStory == .fresh ? first?.type : nil,
                                       companyName: old.lifeStory == .fresh ? first?.name : nil, tutorial: tutorial)
        e.update { fresh, _, _ in
            for key in keptStateKeys { if let v = s.rest[key] { fresh.rest[key] = v } }
        }
        return e
    }
}
