import XCTest
import GameCore
import Countries
import Finance
import Production
@testable import Businesses
@testable import Simulation

final class FarmFactoryPaybackTests: XCTestCase {
    struct Result { var setup: Double; var monthly: Double; var revenue: Double
        var months: Double { monthly > 0 ? setup / monthly : -1 }
        var inputs: String }

    static func run(_ country: String, _ trade: String, choice: Int, abroad: Bool, weeks: Int = 52) throws -> Result? {
        var e = try ScenarioTests.engine(country, seed: 11)
        var id = 0
        var spent = 0.0
        e.update { s, data, ctx in
            guard case .success(let i) = CompanySetup.create(&s, tradeID: trade, cityID: s.player.cityID, data: data, context: ctx) else { return }
            id = i
            if let index = s.companyIndex(i) {
                var knobs = s.companies[index].value(CompanyKey.knobs).object
                knobs[trade == "farm" ? "mix" : "line"] = .number(Double(choice))
                s.companies[index].set(CompanyKey.knobs, .object(knobs))
            }
            let estimate = CompanySetup.estimate(tradeID: trade, cityID: s.player.cityID, size: 1, state: s, data: data)
            Payments.injectCash(&s, companyID: i, amount: (estimate?.total ?? 1_000_000) * 1.5)
            let log = CompanySetup.quickSetup(&s, companyID: i, data: data)
            if ProcessInfo.processInfo.environment["LEDGER_SETUPLOG"] != nil { print("SETUP \(trade)\(choice) \(log) staff \(s.staff(ofBusiness: i).map(\.role)) ownerHours \(s.company(i)?.ownerHours ?? 0)") }
            if let index = s.companyIndex(i) { s.companies[index].set("chose", 1) }
            spent = estimate?.total ?? 0
        }
        guard id != 0 else { return nil }
        for good in e.autoSellGoods { e.setSellsAbroad(good, abroad) }
        var revenue = 0.0
        for week in 0..<weeks {
            for _ in 0..<7 { e.markOwnerAction(id); e.nextDay(); e.payTaxBillIfAffordable() }
            if week >= weeks - 26 { revenue += e.state.company(id)?.lastWeekRevenue ?? 0 }
        }
        guard let co = e.state.company(id) else { return nil }
        let history = co.activityHistory.suffix(6)
        let monthly = history.reduce(0) { $0 + $1.profit } / Double(max(1, history.count))
        let lines = FarmFactory.lines(e.state, companyID: id).map { "\($0.recipeID):\($0.lastBatches)/\($0.lastLimit)" }.joined(separator: " ")
        return Result(setup: spent, monthly: monthly, revenue: revenue / 26, inputs: "\(co.status.rawValue) staff \(e.state.staff(of: co).count) \(lines)")
    }

    func testPrintFarmAndFactoryPayback() throws {
        guard ProcessInfo.processInfo.environment["LEDGER_BALANCE"] != nil else { return }
        for country in (ProcessInfo.processInfo.environment["LEDGER_COUNTRIES"] ?? "NO,UK").split(separator: ",").map(String.init) {
            for (trade, choice) in [("farm", 0), ("factory", 0), ("factory", 1), ("factory", 2), ("factory", 3)] {
                for abroad in [false, true] {
                    guard let r = try Self.run(country, trade, choice: choice, abroad: abroad) else { print("PAY \(country) \(trade) \(choice) not created"); continue }
                    print(String(format: "PAY %@ %@%d abroad=%d setup %.0f monthly %.0f revenue %.0f months %.1f", country, trade, choice, abroad ? 1 : 0, r.setup, r.monthly, r.revenue, r.months), r.inputs)
                }
            }
        }
    }
}
