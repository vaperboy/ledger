import XCTest
import GameCore
import Countries
import Finance
@testable import Businesses
@testable import Events
@testable import Simulation

final class MoneyLoopStakesTests: XCTestCase {
    private func withGroup() throws -> GameEngine {
        var e = try MoneyLoop.rich()
        e.update { s, _, _ in
            s.rest["g27"] = .object(["g": .object(["g1": .object(["name": "Acme Group", "owner": "Pat", "rev": 50_000_000, "m": 0.2, "debt": 1_000_000, "cash": 5_000_000, "strat": "cautious"])])])
        }
        return e
    }

    func testGroupStakeAtEveryAllowedMultiplierNeverRaisesNetWorth() throws {
        for fraction in [0.01, 0.1, 0.5, 1.0] {
            for multiplier in [0.5, 0.6, 0.75, 0.9, 1.0] {
                var e = try withGroup()
                let a = MoneyLoop.book(e)
                let result = e.buyGroupStake(groupID: "g1", fraction: fraction, multiplier: multiplier, chance: 1)
                guard case .success(let paid) = result else { continue }
                let b = MoneyLoop.book(e)
                XCTAssertLessThanOrEqual(b.worth, a.worth + 500, "group stake \(fraction) at multiplier \(multiplier) chance 1: paid \(MoneyLoop.money(paid)), net worth went from \(MoneyLoop.money(a.worth)) to \(MoneyLoop.money(b.worth)), a gain of \(MoneyLoop.money(b.worth - a.worth)) with no wait")
            }
        }
    }

    func testGroupStakeBuyOnlyAtFairIsNotAGainEither() throws {
        var e = try withGroup()
        for _ in 0..<60 {
            let a = MoneyLoop.book(e)
            if case .success(let paid) = e.buyGroupStake(groupID: "g1", fraction: 0.1, multiplier: 1.0, chance: 1) {
                let b = MoneyLoop.book(e)
                return XCTAssertLessThanOrEqual(b.worth, a.worth + 500, "fair stake: paid \(MoneyLoop.money(paid)), net worth +\(MoneyLoop.money(b.worth - a.worth))")
            }
            for _ in 0..<7 { e.nextDay() }
        }
        XCTFail("a fair bid never won in 60 weeks")
    }

    func testGroupStakeBoughtTwiceInTheSameWeekIsRefusedBeyondOneHundredPercent() throws {
        var e = try withGroup()
        _ = e.buyGroupStake(groupID: "g1", fraction: 0.6, multiplier: 1.5, chance: 1)
        let a = MoneyLoop.book(e)
        let r = e.buyGroupStake(groupID: "g1", fraction: 0.6, multiplier: 0.5, chance: 1)
        XCTAssertEqual(r, .failure(.alreadyHold(0.6)))
        XCTAssertEqual(MoneyLoop.book(e).cash, a.cash, accuracy: 0.01)
    }

    func testGroupStakeWithOutOfRangeValuesIsRefused() throws {
        for (f, m) in [(0.1, 0.0), (0.1, -1.0), (0.1, 0.01), (-0.5, 1.0), (0.1, 100.0), (2.0, 1.0)] {
            var e = try withGroup()
            let a = MoneyLoop.book(e)
            _ = e.buyGroupStake(groupID: "g1", fraction: f, multiplier: m, chance: 1)
            let b = MoneyLoop.book(e)
            XCTAssertLessThanOrEqual(b.worth, a.worth + 500, "fraction \(f) multiplier \(m): net worth +\(MoneyLoop.money(b.worth - a.worth))")
            XCTAssertLessThanOrEqual(b.cash, a.cash + 0.01, "fraction \(f) multiplier \(m): cash +\(MoneyLoop.money(b.cash - a.cash))")
        }
    }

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

    func testGroupStakeBelowFairValueIsRefusedWhateverTheCallerChance() throws {
        for multiplier in [0.5, 0.99, Double.nan, -Double.infinity] {
            var e = try withGroup()
            let a = MoneyLoop.book(e)
            XCTAssertEqual(e.buyGroupStake(groupID: "g1", fraction: 0.1, multiplier: multiplier, chance: 1), .failure(.badMultiplier), "multiplier \(multiplier)")
            XCTAssertEqual(MoneyLoop.book(e).cash, a.cash, accuracy: 0.01)
        }
    }

    func testGroupStakeChanceComesFromTheMultiplierNotTheCaller() throws {
        let e = try withGroup()
        let low = e.groupStakeQuote(groupID: "g1", fraction: 0.1, multiplier: 1, chance: 1)
        XCTAssertLessThan(low.chance, 1)
        let high = e.groupStakeQuote(groupID: "g1", fraction: 0.1, multiplier: 1.5, chance: 0)
        XCTAssertEqual(high.chance, 1)
    }

    func testGroupStakeDirectBuyIgnoresTheCallerChanceAndMultiplierFloor() throws {
        var e = try withGroup()
        let a = MoneyLoop.book(e)
        e.update { s, _, c in
            XCTAssertEqual(GroupDeals.buyStake(&s, groupID: "g1", fraction: 0.1, multiplier: 0.5, chance: 1, context: c), .outbid)
            XCTAssertEqual(GroupDeals.buyStake(&s, groupID: "g1", fraction: .nan, multiplier: 1.5, chance: 1, context: c), .outbid)
        }
        XCTAssertEqual(MoneyLoop.book(e).cash, a.cash, accuracy: 0.01)
    }
}
