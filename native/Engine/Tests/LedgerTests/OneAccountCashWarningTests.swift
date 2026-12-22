import XCTest
import GameCore
import Finance
import Simulation
@testable import Businesses

final class OneAccountCashWarningTests: XCTestCase {
    private func threeCafes(seed: Int) throws -> (GameEngine, [Int]) {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "Tester", seed: seed)
        e.update { s, _, _ in Ledger.move(&s, 300_000_000, why: "Test funds") }
        var ids: [Int] = []
        for _ in 0..<3 {
            guard case .success(let id) = e.startCompany(tradeID: "cafe", cityID: e.state.player.cityID) else { throw SetupFailure("start") }
            ids.append(id)
            let cands = try XCTUnwrap(e.searchManagers(companyID: id))
            XCTAssertEqual(e.hireManager(personID: cands[0].id, companyID: id, monthlyWage: cands[0].askingMonthlyWage * 1.3), .ok)
        }
        e.update { s, _, _ in
            s.loans = []
            for id in ids {
                guard let i = s.companyIndex(id) else { continue }
                s.companies[i].status = .open
                s.companies[i].lastWeek = WeekResult(raw: ["rev": 10_000])
            }
        }
        return (e, ids)
    }

    private func setCash(_ e: inout GameEngine, _ value: Double) {
        e.update { s, _, _ in Ledger.move(&s, value - s.cash, why: "Test funds") }
    }

    private func week(_ e: inout GameEngine, _ ids: [Int], sales: [Double], wages: [Double]) {
        e.update { s, data, _ in
            s.week += 1
            var net = 0.0
            for (k, id) in ids.enumerated() {
                guard let i = s.companyIndex(id) else { continue }
                var a = s.companies[i].activity
                a.add("rev", sales[k]); a.add("wages", wages[k])
                s.companies[i].activity = a
                net += sales[k] - wages[k]
            }
            Ledger.move(&s, net, why: "Trading")
            ManagerModel.watchWeekly(&s, data: data)
        }
    }

    private func warnings(_ e: GameEngine) -> [Message] {
        e.state.messages.filter { $0.actionID == "emg37" && $0.value("data")["kind"].string == "cash" }
    }

    func testThreeBusinessesAndAFallingAccountRaiseExactlyOneWarningForNoBusiness() throws {
        var (e, ids) = try threeCafes(seed: 81)
        setCash(&e, 1_200_000)
        for _ in 0..<12 { week(&e, ids, sales: [10_000, 10_000, 10_000], wages: [40_000, 60_000, 30_000]) }
        let list = warnings(e)
        XCTAssertEqual(list.count, 1)
        let m = try XCTUnwrap(list.first)
        XCTAssertEqual(m.companyID, 0)
        XCTAssertEqual(m.title, "Your cash is running low")
        for id in ids { XCTAssertFalse(m.title.contains(try XCTUnwrap(e.state.company(id)).name)) }
        XCTAssertTrue(m.body.contains(try XCTUnwrap(e.state.company(ids[1])).name), m.body)
    }

    func testABigOneOffPurchaseWithHealthyIncomeRaisesNoWarning() throws {
        var (e, ids) = try threeCafes(seed: 82)
        setCash(&e, 5_000_000)
        for _ in 0..<5 { week(&e, ids, sales: [50_000, 50_000, 50_000], wages: [30_000, 30_000, 30_000]) }
        for what in ["Production machine", "Bought a building", "Invested in a fund", "Loan repaid", "Annual tax: balance collected"] {
            setCash(&e, 3_000_000)
            e.update { s, _, _ in
                Payments.playerPays(&s, 2_990_000, label: what)
                if let i = s.companyIndex(ids[0]) { var a = s.companies[i].activity; a.add("oth", 900_000); s.companies[i].activity = a }
            }
            week(&e, ids, sales: [50_000, 50_000, 50_000], wages: [30_000, 30_000, 30_000])
            XCTAssertTrue(warnings(e).isEmpty, what)
            for _ in 0..<2 { week(&e, ids, sales: [50_000, 50_000, 50_000], wages: [30_000, 30_000, 30_000]) }
        }
        XCTAssertTrue(warnings(e).isEmpty)
    }
}
