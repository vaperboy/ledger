import XCTest
import GameCore
import Countries
import Finance
import Businesses
@testable import Events
@testable import Simulation

final class VentureQuotesTests: XCTestCase {
    private func rich() throws -> GameEngine {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "Tester", seed: 92)
        e.update { s, _, _ in
            Ledger.move(&s, 900_000_000, why: "Test funds")
        }
        return e
    }

    func testCommitQuoteMatchesTheAction() throws {
        var e = try rich()
        let offer = e.privateEquityOffers()[0]
        let check = e.fundCommitCheck(offerID: offer.id, amount: offer.minimum)
        XCTAssertEqual(check.result, .ok)
        XCTAssertEqual(e.fundCommitCheck(offerID: offer.id, amount: 1).result, .tooSmall)
        XCTAssertEqual(e.fundCommitCheck(offerID: offer.id, amount: check.netWorth * 2).result, .notRichEnough)
        XCTAssertEqual(e.commitToFund(offerID: offer.id, amount: offer.minimum), check.result)
    }

    func testFundSecondaryAskCounterAcceptedExactly() throws {
        var e = try rich()
        let offer = e.privateEquityOffers()[0]
        XCTAssertEqual(e.commitToFund(offerID: offer.id, amount: offer.minimum), .ok)
        e.update { s, _, _ in
            var pe = s.rest["pe56"]!
            var mine = pe["mine"].array
            mine[0]["nav"] = .number(offer.minimum); mine[0]["paid"] = .number(offer.minimum)
            pe["mine"] = .array(mine); s.rest["pe56"] = pe
        }
        let fund = try XCTUnwrap(e.privateEquityFunds.first)
        let q = e.fundSecondaryQuote(fundID: fund.id)
        XCTAssertEqual(q.proceeds, e.secondaryPrice(fundID: fund.id), accuracy: 0.01)
        var counter: Double?
        for m in stride(from: 1.05, through: 1.4, by: 0.05) where counter == nil {
            var probe = e
            if case .counter(let c)? = probe.sellFundStake(fundID: fund.id, askingMultiplier: m) { counter = c }
        }
        if let c = counter {
            XCTAssertEqual(e.sellFundStake(fundID: fund.id, askingMultiplier: c / q.proceeds), .sold(c))
        } else {
            XCTAssertEqual(e.sellFundStake(fundID: fund.id, askingMultiplier: nil), .sold(q.proceeds))
        }
        XCTAssertNil(e.sellFundStake(fundID: fund.id, askingMultiplier: nil))
        XCTAssertTrue(Ledger.gaps(e.state).isEmpty, "\(Ledger.gaps(e.state))")
    }

}
