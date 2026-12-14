import XCTest
import GameCore
import Countries
import Finance
@testable import Businesses
@testable import Events
@testable import Simulation

final class MoneyLoopEventsRound2Tests: XCTestCase {
    private func withBigOffer(price: Double = 80_000_000, percent: Int = 30, cash: Double = 900_000_000) throws -> GameEngine {
        var e = try MoneyLoop.rich(cash: cash)
        e.update { s, _, _ in
            s.rest[StateKey.bigOffer] = .object(["id": 1, "tgt": "Nord Group", "seller": "Sam", "sellerCo": "Harbor Capital", "pct": .number(Double(percent)), "price": .number(price),
                                                "yld": 0.08, "w": .number(Double(s.week)), "exp": .number(Double(s.week + 3)), "ctr": 0])
        }
        return e
    }

    private func shopWithStock(seed: Int = 21, inventory: Double = 200_000) throws -> (GameEngine, Int) {
        var e = try MoneyLoop.rich(seed: seed, country: "UK")
        let id = ScenarioTests.start(&e, "cafe")
        e.update { s, _, _ in
            guard let i = s.companyIndex(id) else { return }
            s.companies[i].status = .open
            s.companies[i].inventory = inventory
        }
        return (e, id)
    }

    private func partnerCompany(seed: Int = 21) throws -> (GameEngine, Int) {
        var e = try MoneyLoop.rich(seed: seed, country: "UK")
        let id = ScenarioTests.start(&e, "cafe")
        e.update { s, _, _ in
            guard let i = s.companyIndex(id) else { return }
            s.companies[i].status = .open
            s.companies[i].foundedWeek = s.week - 200
            s.companies[i].openedWeek = s.week - 200
            s.companies[i].activityHistory = (0..<12).map { ActivityMonth(monthIndex: $0, revenue: 60_000, profit: 9_000, retained: 0) }
        }
        XCTAssertEqual(e.startSale(companyID: id, percent: 30, method: .offers), .started)
        let price = (CompanySale.estimatedValue(e.state, companyID: id, data: e.data) * 0.3 / 1000).rounded(.down) * 1000
        guard e.addPlayerSaleOffer(companyID: id, buyer: CompanySale.PlayerBuyer(name: "Bea", profileCode: "PB"), price: price), let offer = e.saleListing(companyID: id)?.offers.first,
              e.acceptBuyerOffer(companyID: id, offerID: offer.id) != nil else { throw SetupFailure("no outside shareholder could be created") }
        XCTAssertLessThan(try XCTUnwrap(e.state.company(id)).ownership, 100)
        return (e, id)
    }

    private func dividend(_ e: inout GameEngine, _ id: Int, _ amount: Double) -> Payments.DividendResult {
        var r = Payments.DividendResult.notEnoughCash
        e.update { s, _, _ in r = Payments.payDividend(&s, companyID: id, amount: amount) }
        return r
    }

    func testBigMeetingOfferAcceptedLeavesNetWorthNoHigher() throws {
        for (price, percent, cash) in [(80_000_000.0, 30, 900_000_000.0), (80_000_000, 49, 60_000_000), (1_000_000, 25, 900_000_000), (500_000_000, 40, 900_000_000)] {
            var e = try withBigOffer(price: price, percent: percent, cash: cash)
            let a = MoneyLoop.book(e)
            let r = e.acceptBigMeetingOffer()
            guard r == .ok else { continue }
            MoneyLoop.noGain("big meeting \(percent)% at \(MoneyLoop.money(price)) with \(MoneyLoop.money(cash)) in cash", from: a, to: MoneyLoop.book(e))
            XCTAssertTrue(Ledger.gaps(e.state).isEmpty)
        }
    }

    func testBigMeetingOfferAcceptedTwiceBuysOnce() throws {
        var e = try withBigOffer()
        XCTAssertEqual(e.acceptBigMeetingOffer(), .ok)
        let a = MoneyLoop.book(e)
        let stakes = e.bigMeetingStakes.count
        XCTAssertEqual(e.acceptBigMeetingOffer(), .noOffer)
        XCTAssertEqual(e.bigMeetingStakes.count, stakes)
        MoneyLoop.noGain("accepting the same big meeting offer again", from: a, to: MoneyLoop.book(e))
    }

    func testBigMeetingCounterThenAcceptNeverRaisesNetWorth() throws {
        var accepted = 0
        for seed in 1...12 {
            var e = try MoneyLoop.rich(seed: seed)
            e.update { s, _, _ in
                s.rest[StateKey.bigOffer] = .object(["id": 1, "tgt": "Nord Group", "seller": "Sam", "sellerCo": "Harbor Capital", "pct": 30, "price": 80_000_000, "yld": 0.08,
                                                    "w": .number(Double(s.week)), "exp": .number(Double(s.week + 3)), "ctr": 0])
            }
            let a = MoneyLoop.book(e)
            guard e.counterBigMeetingOffer() == true else { continue }
            XCTAssertNil(e.counterBigMeetingOffer(), "a second counter was allowed")
            guard e.acceptBigMeetingOffer() == .ok else { continue }
            accepted += 1
            MoneyLoop.noGain("seed \(seed): counter, then accept", from: a, to: MoneyLoop.book(e))
        }
        XCTAssertGreaterThan(accepted, 0, "no counter was won in 12 seeds, probe did not run")
    }

    func testBigMeetingWalkingAwayOrAcceptingAfterwardsMovesNoMoney() throws {
        var e = try withBigOffer()
        let a = MoneyLoop.book(e)
        _ = e.walkAwayFromBigMeeting()
        XCTAssertEqual(e.acceptBigMeetingOffer(), .noOffer)
        XCTAssertNil(e.counterBigMeetingOffer())
        MoneyLoop.noGain("walking away then accepting", from: a, to: MoneyLoop.book(e))
        XCTAssertEqual(MoneyLoop.book(e).cash, a.cash, accuracy: 0.01)
    }

    func testBigMeetingFinancingAlwaysAddsUpAndNeverLendsMoreThanSixtyPercent() throws {
        let e = try withBigOffer()
        for price in [1.0, 1_000, 1_000_000, 80_000_000, 1e12, 1e15] {
            let f = e.bigMeetingFinancing(price: price)
            XCTAssertEqual(f.own + f.borrow, price, accuracy: 1, "price \(price): own \(f.own) plus borrow \(f.borrow)")
            XCTAssertLessThanOrEqual(f.borrow, (price * 0.6).rounded() + 1)
            XCTAssertGreaterThanOrEqual(f.borrow, 0)
            XCTAssertGreaterThanOrEqual(f.own, 0)
        }
    }

    func testStockInsuranceClaimLargerThanTheLossPaysOnlyTheStockLost() throws {
        let amounts: [Double] = [-1, 0, .nan, .infinity, 1e15, 50_000, 5_000_000]
        for amount in amounts {
            var (e, id) = try shopWithStock()
            XCTAssertEqual(e.toggleInsurancePolicy(companyID: id, product: StockInsurance.product), .done)
            for claim in 1...2 {
                let stockBefore = try XCTUnwrap(e.state.company(id)).inventory
                let cashBefore = e.state.cash
                e.update { s, d, _ in StockInsurance.settle(&s, companyID: id, amount: amount, data: d) }
                let stockLost = stockBefore - (try XCTUnwrap(e.state.company(id)).inventory)
                let paid = e.state.cash - cashBefore
                XCTAssertLessThanOrEqual(paid, stockLost + MoneyLoop.tolerance, "claim \(claim) of \(amount): \(MoneyLoop.money(stockLost)) of stock lost, insurer paid \(MoneyLoop.money(paid))")
                XCTAssertFalse(e.state.cash.isNaN)
                XCTAssertGreaterThanOrEqual(stockLost, 0)
            }
            XCTAssertTrue(Ledger.gaps(e.state).isEmpty)
        }
    }

    func testStockInsuranceClaimForStockThatWasNeverHeldPaysNothing() throws {
        for amount in [1_000_000.0, 1e9, .infinity, .nan] {
            var (e, id) = try shopWithStock(inventory: 0)
            XCTAssertEqual(e.toggleInsurancePolicy(companyID: id, product: StockInsurance.product), .done)
            let a = MoneyLoop.book(e)
            e.update { s, d, _ in StockInsurance.settle(&s, companyID: id, amount: amount, data: d) }
            MoneyLoop.noGain("a claim of \(MoneyLoop.money(amount)) with no stock held", from: a, to: MoneyLoop.book(e))
        }
    }

    func testInsurancePolicyBoughtAndDroppedRepeatedlyIsNeverPaidAndNeverRefunded() throws {
        var (e, id) = try shopWithStock()
        let products = try XCTUnwrap(e.coverageOverview(companyID: id)).policies.map(\.id)
        XCTAssertFalse(products.isEmpty)
        let a = MoneyLoop.book(e)
        for _ in 0..<6 { for product in products { _ = e.toggleInsurancePolicy(companyID: id, product: product) } }
        MoneyLoop.noGain("every policy switched on and off six times", from: a, to: MoneyLoop.book(e))
        for product in products + ["", "nonsense"] { _ = e.toggleInsurancePolicy(companyID: id, product: product) }
        MoneyLoop.noGain("every policy switched on once more", from: a, to: MoneyLoop.book(e))
    }

    func testBuyingTheSamePolicyTwiceChargesAndPaysNothingTheSecondTime() throws {
        var (e, id) = try shopWithStock()
        let product = try XCTUnwrap(e.coverageOverview(companyID: id)?.policies.first { !$0.isOn }).id
        let first = e.buyInsurance(companyID: id, product: product, receiptCompanyID: id)
        XCTAssertEqual(first.result, .done)
        let a = MoneyLoop.book(e)
        let again = e.buyInsurance(companyID: id, product: product, receiptCompanyID: id)
        XCTAssertNotEqual(again.result, .done)
        MoneyLoop.noGain("buying a policy already held", from: a, to: MoneyLoop.book(e))
    }

    func testDividendToOtherShareholdersOfAnyAmountNeverRaisesCashOrNetWorth() throws {
        let (base, id) = try partnerCompany()
        let cash = base.state.cash
        for amount in [-1, 0, Double.nan, .infinity, -.infinity, 1e15, 1_000, cash, cash * 10] {
            var e = base
            let a = MoneyLoop.book(e)
            let r = dividend(&e, id, amount)
            let b = MoneyLoop.book(e)
            XCTAssertFalse(b.cash.isNaN || b.worth.isNaN, "dividend \(amount) (\(r)): cash or net worth is not a number")
            MoneyLoop.noGain("dividend of \(amount) (\(r))", from: a, to: b)
            XCTAssertTrue(Ledger.gaps(e.state).isEmpty, "dividend \(amount) left a gap in the ledger")
        }
    }

    func testDividendLargerThanCashIsRefusedAndMovesNothing() throws {
        let (base, id) = try partnerCompany()
        var e = base
        let a = MoneyLoop.book(e)
        let r = dividend(&e, id, base.state.cash * 100)
        XCTAssertEqual(r, .notEnoughCash)
        XCTAssertEqual(MoneyLoop.book(e).cash, a.cash, accuracy: 0.01)
    }

    func testDividendPaidTwiceInTheSameWeekCostsTwiceAndNeverReturnsMoney() throws {
        var (e, id) = try partnerCompany()
        let a = MoneyLoop.book(e)
        _ = dividend(&e, id, 10_000)
        let b = MoneyLoop.book(e)
        _ = dividend(&e, id, 10_000)
        let c = MoneyLoop.book(e)
        XCTAssertLessThanOrEqual(c.cash, b.cash + 0.01)
        XCTAssertLessThanOrEqual(b.cash, a.cash + 0.01)
        XCTAssertLessThanOrEqual(c.worth, a.worth + MoneyLoop.tolerance)
    }

    func testDividendPolicyTurnedOnAndOffRepeatedlyPaysNothingInTheSameWeek() throws {
        var (e, id) = try partnerCompany()
        let a = MoneyLoop.book(e)
        for _ in 0..<5 { for policy in Shareholders.policies + ["nonsense", ""] { _ = e.setDividendPolicy(companyID: id, policy: policy) } }
        MoneyLoop.noGain("dividend policy changed repeatedly", from: a, to: MoneyLoop.book(e))
    }

    func testMoneyMovesOfNotANumberOrInfiniteAmountsChangeNothing() throws {
        let (base, id) = try partnerCompany()
        for amount in [Double.nan, .infinity, -.infinity] {
            var e = base
            let a = MoneyLoop.book(e)
            e.update { s, _, _ in
                Payments.playerPays(&s, amount, label: "Probe")
                Payments.playerReceives(&s, amount, label: "Probe")
                Payments.companyReceives(&s, companyID: id, amount: amount, category: nil, label: "Probe")
                _ = Payments.companyPays(&s, companyID: id, amount: amount, category: nil, label: "Probe")
                _ = Payments.payDividend(&s, companyID: id, amount: amount)
            }
            let b = MoneyLoop.book(e)
            XCTAssertEqual(b.cash, a.cash, accuracy: 0.01, "amount \(amount) moved cash")
            XCTAssertEqual(b.worth, a.worth, accuracy: 1, "amount \(amount) moved net worth")
        }
    }
}
