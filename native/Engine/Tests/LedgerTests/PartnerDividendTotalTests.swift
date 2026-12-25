import XCTest
import GameCore
import Finance
import Businesses
@testable import Events
@testable import Simulation

final class PartnerDividendTotalTests: XCTestCase {
    private func partnered(seed: Int) throws -> (engine: GameEngine, id: Int) {
        var e = try GameEngine.newTestGame(countryCode: "NO", playerName: "Tester", seed: seed)
        e.update { s, _, _ in Ledger.move(&s, 300_000_000, why: "Test funds") }
        guard case .success(let id) = e.startCompany(tradeID: "cafe", cityID: e.state.player.cityID) else { throw SetupFailure("could not start a company") }
        e.update { s, _, _ in if let i = s.companyIndex(id) { s.companies[i].status = .open } }
        let price = e.jvFairPrice(companyID: id, pct: 20)
        XCTAssertNil(e.jvRemoteJoin(companyID: id, playerID: "0b4c7a52-1111-4222-8333-444455556666", name: "Ingrid Solheim", pct: 20, price: price))
        e.jvSetRemote(companyID: id, ventureID: "venture-1")
        e.update { s, d, c in
            guard let i = s.companyIndex(id) else { return }
            s.companies[i].activityHistory = (0..<12).map { ActivityMonth(monthIndex: $0, revenue: 90_000, profit: 40_000) }
            s.companies[i].set(CompanyKey.dividendPolicy, "mid")
        }
        return (e, id)
    }

    private func quarter(_ e: inout GameEngine, _ id: Int) -> Double {
        e.update { s, d, c in
            guard let i = s.companyIndex(id) else { return }
            s.week += 13
            Shareholders.quarter(&s, i, data: d, context: c)
        }
        return e.lastDividendDecision(companyID: id)?.paid ?? 0
    }

    func testEveryQuarterNotYetSentIsPaidInOneGo() throws {
        var (e, id) = try partnered(seed: 911)
        let total = quarter(&e, id) + quarter(&e, id) + quarter(&e, id)
        XCTAssertGreaterThan(total, 0)
        let batch = try XCTUnwrap(e.jvNextDividendBatch(companyID: id, cap: 1e12))
        XCTAssertEqual(batch.amount, total, accuracy: 1)
    }

    func testABatchStaysTheSameUntilTheServerAnswersAndARefusalKeepsTheMoneyOwed() throws {
        var (e, id) = try partnered(seed: 912)
        let first = quarter(&e, id)
        let batch = try XCTUnwrap(e.jvNextDividendBatch(companyID: id, cap: 1e12))
        let second = quarter(&e, id)
        XCTAssertEqual(e.jvNextDividendBatch(companyID: id, cap: 1e12), batch)
        e.jvCloseDividendBatch(companyID: id, ref: batch.ref, sent: false)
        let joined = try XCTUnwrap(e.jvNextDividendBatch(companyID: id, cap: 1e12))
        XCTAssertEqual(joined.amount, first + second, accuracy: 1)
        XCTAssertNotEqual(joined.ref, batch.ref)
        e.jvCloseDividendBatch(companyID: id, ref: joined.ref, sent: true)
        XCTAssertNil(e.jvNextDividendBatch(companyID: id, cap: 1e12))
    }

    func testWhatIsOverTheServerLimitWaitsForTheNextTime() throws {
        var (e, id) = try partnered(seed: 913)
        let total = quarter(&e, id) + quarter(&e, id)
        let capped = try XCTUnwrap(e.jvNextDividendBatch(companyID: id, cap: 1_000))
        XCTAssertEqual(capped.amount, 1_000, accuracy: 0.001)
        e.jvCloseDividendBatch(companyID: id, ref: capped.ref, sent: true)
        let rest = try XCTUnwrap(e.jvNextDividendBatch(companyID: id, cap: 1e12))
        XCTAssertEqual(rest.amount, total - 1_000, accuracy: 1)
    }
}
