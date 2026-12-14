import XCTest
import GameCore
import Countries
import Finance
@testable import Businesses
@testable import Events
@testable import Simulation

final class MoneyLoopCompanySaleRound2Tests: XCTestCase {
    private let strangePrices: [Double] = [-1, 0, .nan, .infinity, -.infinity]

    private func shop(seed: Int = 21) throws -> (GameEngine, Int) {
        var e = try MoneyLoop.rich(seed: seed, country: "UK")
        let id = ScenarioTests.start(&e, "cafe")
        e.update { s, _, _ in
            guard let i = s.companyIndex(id) else { return }
            s.companies[i].status = .open
            s.companies[i].foundedWeek = s.week - 200
            s.companies[i].openedWeek = s.week - 200
            s.companies[i].activityHistory = (0..<12).map { ActivityMonth(monthIndex: $0, revenue: 60_000, profit: 9_000, retained: 0) }
        }
        return (e, id)
    }

    private func worthNeverRises(_ what: String, from a: MoneyLoopBook, to b: MoneyLoopBook, slack: Double = MoneyLoop.tolerance, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertLessThanOrEqual(b.worth, a.worth + slack, "\(what): net worth went from \(MoneyLoop.money(a.worth)) to \(MoneyLoop.money(b.worth)), a gain of \(MoneyLoop.money(b.worth - a.worth)); cash went from \(MoneyLoop.money(a.cash)) to \(MoneyLoop.money(b.cash))", file: file, line: line)
    }

    private func worth(_ e: GameEngine, _ id: Int) -> Double { CompanySale.estimatedValue(e.state, companyID: id, data: e.data) }

    private func listedWithOffer(_ e: inout GameEngine, _ id: Int, percent: Int, price: Double, buyer: String = "Bea") throws -> CompanySale.Offer {
        XCTAssertEqual(e.startSale(companyID: id, percent: percent, method: .offers), .started)
        XCTAssertTrue(e.addPlayerSaleOffer(companyID: id, buyer: CompanySale.PlayerBuyer(name: buyer, profileCode: "P-\(buyer)"), price: price), "the offer was refused, probe cannot judge")
        return try XCTUnwrap(e.saleListing(companyID: id)?.offers.first)
    }

    func testAcceptingTheSameBuyerOfferTwicePaysOnce() throws {
        var (e, id) = try shop()
        let offer = try listedWithOffer(&e, id, percent: 100, price: worth(e, id))
        XCTAssertNotNil(e.acceptBuyerOffer(companyID: id, offerID: offer.id))
        let a = MoneyLoop.book(e)
        XCTAssertNil(e.acceptBuyerOffer(companyID: id, offerID: offer.id))
        MoneyLoop.noGain("accepting a sold company's offer again", from: a, to: MoneyLoop.book(e))
        XCTAssertTrue(Ledger.gaps(e.state).isEmpty)
    }

    func testAcceptingAPartOfferTwicePaysOnce() throws {
        var (e, id) = try shop()
        let offer = try listedWithOffer(&e, id, percent: 30, price: worth(e, id) * 0.3)
        XCTAssertNotNil(e.acceptBuyerOffer(companyID: id, offerID: offer.id))
        let a = MoneyLoop.book(e)
        XCTAssertNil(e.acceptBuyerOffer(companyID: id, offerID: offer.id))
        MoneyLoop.noGain("accepting a part sale offer again", from: a, to: MoneyLoop.book(e))
    }

    func testPlayerOfferThatIsNotAPriceIsRefusedAndMovesNoMoney() throws {
        for price in strangePrices {
            var (e, id) = try shop()
            XCTAssertEqual(e.startSale(companyID: id, percent: 100, method: .offers), .started)
            let a = MoneyLoop.book(e)
            _ = e.addPlayerSaleOffer(companyID: id, buyer: CompanySale.PlayerBuyer(name: "Bea", profileCode: "PB"), price: price)
            if let offer = e.saleListing(companyID: id)?.offers.first { _ = e.acceptBuyerOffer(companyID: id, offerID: offer.id) }
            let b = MoneyLoop.book(e)
            XCTAssertFalse(b.cash.isNaN || b.worth.isNaN, "offer \(price): cash or net worth is not a number")
            MoneyLoop.noGain("offer of \(price) for a company worth \(MoneyLoop.money(worth(e, id)))", from: a, to: b)
            XCTAssertTrue(Ledger.gaps(e.state).isEmpty)
        }
    }

    func testPlayerOfferFarAboveWhatTheCompanyIsWorthIsNotAddedAndPaysNothing() throws {
        for multiple in [3.0, 10.0, 1000.0, 1e6] {
            var (e, id) = try shop()
            let value = worth(e, id)
            XCTAssertEqual(e.startSale(companyID: id, percent: 100, method: .offers), .started)
            let a = MoneyLoop.book(e)
            let added = e.addPlayerSaleOffer(companyID: id, buyer: CompanySale.PlayerBuyer(name: "Bea", profileCode: "PB"), price: value * multiple)
            XCTAssertFalse(added, "an offer of \(MoneyLoop.money(value * multiple)) for a company worth \(MoneyLoop.money(value)) was added")
            if let offer = e.saleListing(companyID: id)?.offers.first { _ = e.acceptBuyerOffer(companyID: id, offerID: offer.id) }
            let b = MoneyLoop.book(e)
            XCTAssertLessThanOrEqual(b.cash - a.cash, value * 2, "cash rose by \(MoneyLoop.money(b.cash - a.cash))")
        }
    }

    func testCounteringABuyerAtAnyPriceNeverPaysMoreThanTheBuyersLimit() throws {
        for ask in [-1, 0, .nan, .infinity, -.infinity, 1e15, 1e19, 1e9] as [Double] {
            var (e, id) = try shop()
            let value = worth(e, id)
            let offer = try listedWithOffer(&e, id, percent: 100, price: value * 0.9)
            let a = MoneyLoop.book(e)
            _ = e.counterBuyer(companyID: id, offerID: offer.id, price: ask)
            if let now = e.saleListing(companyID: id)?.offers.first { _ = e.acceptBuyerOffer(companyID: id, offerID: now.id) }
            let b = MoneyLoop.book(e)
            XCTAssertLessThanOrEqual(b.cash - a.cash, value * 1.5, "counter at \(ask) on a company worth \(MoneyLoop.money(value)): cash rose by \(MoneyLoop.money(b.cash - a.cash))")
            XCTAssertFalse(b.cash.isNaN)
        }
    }

    func testSaleOfNoMoreThanTheCompanyIsWorthLeavesNetWorthNoHigher() throws {
        for percent in [10, 30, 51, 100] {
            var (e, id) = try shop()
            let a = MoneyLoop.book(e)
            let offer = try listedWithOffer(&e, id, percent: percent, price: (worth(e, id) * Double(percent) / 100 / 1000).rounded(.down) * 1000)
            _ = e.acceptBuyerOffer(companyID: id, offerID: offer.id)
            worthNeverRises("\(percent)% sold at its estimated value", from: a, to: MoneyLoop.book(e))
        }
    }

    func testSaleQuoteYouGetNeverExceedsWhatTheStakeIsWorth() throws {
        let (e, id) = try shop()
        for method in CompanySale.Method.allCases {
            for percent in [-100, 0, 9, 10, 55, 100, 101, 100_000, Int.max, Int.min] {
                guard let q = e.saleQuote(companyID: id, percent: percent, method: method) else { continue }
                XCTAssertLessThanOrEqual(q.youGet, q.stakeValue + 1, "\(method) at \(percent)%: you get \(MoneyLoop.money(q.youGet)) for a stake worth \(MoneyLoop.money(q.stakeValue))")
                XCTAssertGreaterThanOrEqual(q.fee, 0)
                XCTAssertGreaterThanOrEqual(q.tax, 0)
            }
        }
    }

    func testStartingASaleWithOddPercentOrReserveMovesNoMoney() throws {
        for percent in [-5, 0, 9, 101, Int.max, Int.min] {
            for reserve in [-1, 0, Double.nan, .infinity, 1e15] {
                var (e, id) = try shop()
                let a = MoneyLoop.book(e)
                _ = e.startSale(companyID: id, percent: percent, method: .bidding, reserve: reserve)
                _ = e.hammerSale(companyID: id)
                MoneyLoop.noGain("auction at \(percent)% reserve \(reserve) with no bids", from: a, to: MoneyLoop.book(e))
                let c = MoneyLoop.book(e)
                _ = e.startSale(companyID: id, percent: percent, method: .offers)
                XCTAssertTrue(c.cash.isFinite)
                MoneyLoop.noGain("offers at \(percent)%", from: c, to: MoneyLoop.book(e))
            }
        }
    }

    func testAuctionHammeredTwiceAndAuctionFeeNeverMakeMoney() throws {
        var (e, id) = try shop()
        let value = worth(e, id)
        XCTAssertEqual(e.startSale(companyID: id, percent: 100, method: .bidding, reserve: value * 0.3), .started)
        XCTAssertTrue(e.addPlayerSaleOffer(companyID: id, buyer: CompanySale.PlayerBuyer(name: "High", profileCode: "P3"), price: value * 0.9))
        let a = MoneyLoop.book(e)
        XCTAssertNotNil(e.hammerSale(companyID: id))
        let b = MoneyLoop.book(e)
        XCTAssertNil(e.hammerSale(companyID: id))
        MoneyLoop.noGain("hammering a sold company again", from: b, to: MoneyLoop.book(e))
        XCTAssertLessThanOrEqual(b.worth, a.worth + MoneyLoop.tolerance, "an auction at 90% of value raised net worth by \(MoneyLoop.money(b.worth - a.worth))")
    }

    func testListingAndWithdrawingASaleRepeatedlyIsNotAFreeLoop() throws {
        var (e, id) = try shop()
        let a = MoneyLoop.book(e)
        for _ in 0..<10 {
            XCTAssertEqual(e.startSale(companyID: id, percent: 100, method: .offers), .started)
            e.update { s, _, _ in CompanySale.withdraw(&s, companyID: id) }
        }
        MoneyLoop.noGain("ten sale listings withdrawn", from: a, to: MoneyLoop.book(e))
    }

    func testSellingAPartThenBuyingItBackTheSameWeekNeverRaisesNetWorth() throws {
        for percent in [10, 30, 49, 51, 80] {
            for markup in [0.5, 1.0] {
                var (e, id) = try shop()
                let a = MoneyLoop.book(e)
                let offer = try listedWithOffer(&e, id, percent: percent, price: (worth(e, id) * Double(percent) / 100 * markup / 1000).rounded(.down) * 1000)
                guard e.acceptBuyerOffer(companyID: id, offerID: offer.id) != nil else { continue }
                guard let price = e.buyBackPrice(companyID: id, holder: "Bea") else { XCTFail("\(percent)% sold to Bea but no buy-back price"); continue }
                XCTAssertTrue(e.buyBackStake(companyID: id, holder: "Bea"), "buy-back at \(MoneyLoop.money(price)) was refused")
                worthNeverRises("sold \(percent)% at \(markup) of value and bought it back for \(MoneyLoop.money(price))", from: a, to: MoneyLoop.book(e))
                XCTAssertTrue(Ledger.gaps(e.state).isEmpty)
            }
        }
    }

    func testBuyingBackAStakeTwiceOrFromAStrangerChangesNothingTheSecondTime() throws {
        var (e, id) = try shop()
        let offer = try listedWithOffer(&e, id, percent: 30, price: worth(e, id) * 0.3)
        _ = e.acceptBuyerOffer(companyID: id, offerID: offer.id)
        XCTAssertTrue(e.buyBackStake(companyID: id, holder: "Bea"))
        let a = MoneyLoop.book(e)
        XCTAssertFalse(e.buyBackStake(companyID: id, holder: "Bea"))
        XCTAssertFalse(e.buyBackStake(companyID: id, holder: "Nobody"))
        XCTAssertFalse(e.buyBackStake(companyID: id, holder: ""))
        XCTAssertFalse(e.buyBackStake(companyID: -1, holder: "Bea"))
        XCTAssertEqual(MoneyLoop.book(e).cash, a.cash, accuracy: 0.01)
        XCTAssertEqual(MoneyLoop.book(e).worth, a.worth, accuracy: 1)
    }

    func testBuyBackPriceIsNeverBelowTheStakeValue() throws {
        var (e, id) = try shop()
        let offer = try listedWithOffer(&e, id, percent: 40, price: worth(e, id) * 0.4)
        _ = e.acceptBuyerOffer(companyID: id, offerID: offer.id)
        let holder = try XCTUnwrap(e.owners(companyID: id).first { $0.name == "Bea" })
        let price = try XCTUnwrap(e.buyBackPrice(companyID: id, holder: "Bea"))
        XCTAssertGreaterThanOrEqual(price, worth(e, id) * holder.pct / 100 - 1000, "buy-back price \(MoneyLoop.money(price)) is below the \(MoneyLoop.money(holder.pct))% stake of a company worth \(MoneyLoop.money(worth(e, id)))")
    }

    func testClosingThenReopeningACompanyRepeatedlyNeverPaysOrSavesMoney() throws {
        for weeks in [1, 4, 52, 100_000, 0, -3] {
            var (e, id) = try shop()
            let a = MoneyLoop.book(e)
            for _ in 0..<5 {
                _ = e.closeCompany(companyID: id, weeks: weeks)
                _ = e.reopenCompany(companyID: id)
            }
            MoneyLoop.noGain("close for \(weeks) weeks and reopen, five times", from: a, to: MoneyLoop.book(e))
            XCTAssertTrue(Ledger.gaps(e.state).isEmpty)
        }
    }

    func testClosingAndReopeningWithRentGivenUpNeverReturnsMoreThanItCosts() throws {
        var (e, id) = try shop()
        let a = MoneyLoop.book(e)
        _ = e.closeCompany(companyID: id, weeks: 4, giveUpRent: true, pauseSubscriptions: true)
        _ = e.reopenCompany(companyID: id)
        MoneyLoop.noGain("close with the rent given up and reopen", from: a, to: MoneyLoop.book(e))
    }

    func testReopeningAnOpenCompanyOrAWoundUpOneChangesNothing() throws {
        var (e, id) = try shop()
        let a = MoneyLoop.book(e)
        XCTAssertEqual(e.reopenCompany(companyID: id), .notOpen)
        XCTAssertEqual(e.reopenCompany(companyID: -1), .unknown)
        MoneyLoop.noGain("reopening an open company", from: a, to: MoneyLoop.book(e))
        let offer = try listedWithOffer(&e, id, percent: 100, price: worth(e, id))
        _ = e.acceptBuyerOffer(companyID: id, offerID: offer.id)
        let b = MoneyLoop.book(e)
        _ = e.reopenCompany(companyID: id)
        _ = e.closeCompany(companyID: id, weeks: 3)
        MoneyLoop.noGain("reopening a sold company", from: b, to: MoneyLoop.book(e))
        XCTAssertNotEqual(e.state.company(id)?.status, .open, "a sold company came back to life")
    }

    func testWindingUpACompanyTwiceOrThenReopeningPaysOnceAndNeverRaisesNetWorth() throws {
        var (e, id) = try shop()
        let a = MoneyLoop.book(e)
        XCTAssertTrue(e.windUpCompany(companyID: id), "the shop could not be wound up, probe cannot judge")
        let b = MoneyLoop.book(e)
        worthNeverRises("winding up a company at its estimate", from: a, to: b)
        XCTAssertFalse(e.windUpCompany(companyID: id))
        _ = e.reopenCompany(companyID: id)
        worthNeverRises("winding up again and reopening", from: b, to: MoneyLoop.book(e))
    }

    func testServerSaleCompletedAtAPriceThatIsNotAPriceMovesNoMoney() throws {
        for price in [-1, .nan, .infinity, -.infinity] as [Double] {
            var (e, id) = try shop()
            let a = MoneyLoop.book(e)
            e.update { s, d, c in
                XCTAssertFalse(CompanySale.completeServerSale(&s, companyID: id, price: price, buyer: "Zed", data: d, context: c))
                XCTAssertFalse(CompanySale.completeServerStakeSale(&s, companyID: id, price: price, buyer: "Zed", data: d, context: c))
            }
            let b = MoneyLoop.book(e)
            XCTAssertEqual(b.cash, a.cash, accuracy: 0.01, "server sale at \(price) moved cash")
            XCTAssertTrue(e.state.company(id)?.status.isLive == true, "server sale at \(price) sold the company")
        }
    }

    func testPlayerOfferIsRefusedAboveTwiceTheEnginesOwnValueButTheValueItselfIsTaken() throws {
        var (e, id) = try shop()
        XCTAssertEqual(e.startSale(companyID: id, percent: 100, method: .offers), .started)
        let value = worth(e, id)
        XCTAssertFalse(e.addPlayerSaleOffer(companyID: id, buyer: CompanySale.PlayerBuyer(name: "Hi", profileCode: "PH"), price: value * 2.5))
        XCTAssertTrue(e.addPlayerSaleOffer(companyID: id, buyer: CompanySale.PlayerBuyer(name: "Fair", profileCode: "PF"), price: value))
    }
}
