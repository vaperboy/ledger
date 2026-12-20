import XCTest
import GameCore
import Countries
import Finance
@testable import Businesses
@testable import Events
@testable import Simulation

final class MoneyLoopStakesTests: XCTestCase {

    func testPrivateEquityFundCommitThenSellAtEveryAskPaysNoMoreThanNav() throws {
        var e = try MoneyLoop.rich()
        let offer = e.privateEquityOffers()[0]
        XCTAssertEqual(e.commitToFund(offerID: offer.id, amount: offer.minimum), .ok)
        let fund0 = try XCTUnwrap(e.privateEquityFunds.first)
        for ask in [nil, 0.5, 1.0, 1.1, 1.2, 1.3, 1.4] as [Double?] {
            var c = e
            let a = MoneyLoop.book(c)
            let out = c.sellFundStake(fundID: fund0.id, askingMultiplier: ask)
            XCTAssertLessThanOrEqual(out?.proceeds ?? 0, 1, "week of commit, ask \(String(describing: ask)): fund with nav 0 paid \(String(describing: out?.proceeds))")
            MoneyLoop.noGain("fund commit then sell in the same week, ask \(String(describing: ask))", from: a, to: MoneyLoop.book(c))
        }
        for _ in 0..<(7 * 40) { e.nextDay() }
        let fund = try XCTUnwrap(e.privateEquityFunds.first { $0.id == fund0.id })
        XCTAssertGreaterThan(fund.nav, 0, "no capital called after 40 weeks, probe cannot judge")
        for ask in [nil, 0.5, 1.0, 1.1, 1.2, 1.3, 1.4] as [Double?] {
            var c = e
            let a = c.state.cash
            let out = c.sellFundStake(fundID: fund.id, askingMultiplier: ask)
            let got = c.state.cash - a
            XCTAssertLessThanOrEqual(got, fund.nav + 1, "fund stake with nav \(MoneyLoop.money(fund.nav)) sold at ask \(String(describing: ask)) paid \(MoneyLoop.money(got)) (\(String(describing: out)))")
        }
    }

    func testPrivateEquitySellTwiceInTheSameWeekPaysOnce() throws {
        var e = try MoneyLoop.rich()
        let offer = e.privateEquityOffers()[0]
        XCTAssertEqual(e.commitToFund(offerID: offer.id, amount: offer.minimum), .ok)
        for _ in 0..<(7 * 40) { e.nextDay() }
        let id = try XCTUnwrap(e.privateEquityFunds.first?.id)
        _ = e.sellFundStake(fundID: id)
        let a = MoneyLoop.book(e)
        XCTAssertNil(e.sellFundStake(fundID: id))
        XCTAssertNil(e.sellFundStake(fundID: id, askingMultiplier: 1.4))
        MoneyLoop.noGain("selling a sold fund stake again", from: a, to: MoneyLoop.book(e))
    }

    func testPrivateEquityCommitWithNegativeAmountIsRefused() throws {
        var e = try MoneyLoop.rich()
        let offer = e.privateEquityOffers()[0]
        let a = MoneyLoop.book(e)
        let r = e.commitToFund(offerID: offer.id, amount: -offer.minimum)
        XCTAssertNotEqual(r, .ok, "a commitment of a negative amount was accepted")
        MoneyLoop.noGain("negative fund commitment", from: a, to: MoneyLoop.book(e))
    }

}
