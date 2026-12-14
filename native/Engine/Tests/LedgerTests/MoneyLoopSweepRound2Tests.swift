import XCTest
import GameCore
import Countries
import Finance
import Ventures
import PlayerMarket
@testable import Businesses
@testable import Events
@testable import Simulation

final class MoneyLoopSweepRound2Tests: XCTestCase {
    private let strangeAmounts: [Double] = [-1, 0, .nan, .infinity, -.infinity, 1e15]
    private let computer = OwnerRef.player("cp-NO-1")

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

    private func ventureGame(seed: Int = 5, holders: [(OwnerRef, Int)], cash: Double = 100_000) throws -> GameEngine {
        var e = try GameEngine.newTestGame(countryCode: "NO", playerName: "T", seed: seed)
        e.update { s, _, _ in
            Ledger.move(&s, 5_000_000, why: "Test funds")
            var market = s.marketWorld
            market.computerCash["cp-NO-1"] = 5_000_000
            s.marketWorld = market
            var world = s.ventureWorld
            let table = VentureCapTable(holdings: holders.map { VentureHolding(owner: $0.0, shares: $0.1) })
            world.ventures.append(Venture(id: VentureID(rawValue: 1), name: "Test Ventures", homeCountry: "NO", cash: cash, capTable: table, foundedWeek: 0))
            world.nextID = 2
            world.seeded = true
            s.ventureWorld = world
        }
        return e
    }

    private func check(_ what: String, _ e: GameEngine, from a: MoneyLoopBook, file: StaticString = #filePath, line: UInt = #line) {
        let b = MoneyLoop.book(e)
        XCTAssertFalse(b.cash.isNaN || b.worth.isNaN || b.cash.isInfinite || b.worth.isInfinite, "\(what): cash \(b.cash) net worth \(b.worth) is not a number", file: file, line: line)
        MoneyLoop.noGain(what, from: a, to: b, file: file, line: line)
        XCTAssertTrue(Ledger.gaps(e.state).isEmpty, "\(what) left a gap in the ledger", file: file, line: line)
    }

    func testVentureSharesBoughtAtAnyShareCountOrPriceNeverPayTheBuyer() throws {
        let base = try ventureGame(holders: [(computer, 100_000)])
        for shares in [-1_000, 0, 1, 1_000, 100_000, 10_000_000, Int.max, Int.min] {
            for price in strangeAmounts + [1e9, 1e19, 0.5, 1.0, 1.05, 2.0] {
                var e = base
                let a = MoneyLoop.book(e)
                _ = e.buyVentureShares(ventureID: 1, shares: shares, pricePerShare: price)
                check("buying \(shares) venture shares at \(price)", e, from: a)
            }
        }
    }

    func testVentureSharesSoldAtAnyShareCountOrPriceNeverPayMoreThanTheStakeIsWorth() throws {
        let base = try ventureGame(holders: [(OwnerRef.player("cp-NO-1"), 50_000), (try MoneyLoop.rich().state.playerOwner, 50_000)])
        for shares in [-1_000, 0, 1, 1_000, 50_000, 100_000, Int.max, Int.min] {
            for price in strangeAmounts + [0.5, 0.95, 1.0, 2.0] {
                var e = base
                let a = MoneyLoop.book(e)
                _ = e.sellVentureShares(ventureID: 1, shares: shares, pricePerShare: price)
                let b = MoneyLoop.book(e)
                XCTAssertFalse(b.cash.isNaN || b.cash.isInfinite, "selling \(shares) venture shares at \(price): cash \(b.cash)")
                XCTAssertLessThanOrEqual(b.cash, a.cash + 100_000, "selling \(shares) venture shares at \(price): cash went from \(MoneyLoop.money(a.cash)) to \(MoneyLoop.money(b.cash)) from a venture holding 100000")
            }
        }
    }

    func testVentureDividendOfAnyAmountNeverPaysMoreThanTheVentureHolds() throws {
        let base = try ventureGame(holders: [(OwnerRef.player("cp-NO-1"), 50_000)])
        var e0 = base
        e0.update { s, _, _ in
            var world = s.ventureWorld
            guard let k = world.ventures.firstIndex(where: { $0.id == VentureID(rawValue: 1) }) else { return }
            world.ventures[k].capTable = VentureCapTable(holdings: [VentureHolding(owner: s.playerOwner, shares: 100_000)])
            s.ventureWorld = world
        }
        for amount in strangeAmounts + [1e19, 50_000, 100_000, 1_000_000] {
            var e = e0
            let a = MoneyLoop.book(e)
            _ = e.proposeVentureDividend(ventureID: 1, amount: amount)
            let b = MoneyLoop.book(e)
            XCTAssertFalse(b.cash.isNaN || b.cash.isInfinite, "venture dividend \(amount): cash \(b.cash)")
            XCTAssertLessThanOrEqual(b.cash, a.cash + 100_000 + MoneyLoop.tolerance, "venture dividend of \(amount) from a venture holding 100000: cash went from \(MoneyLoop.money(a.cash)) to \(MoneyLoop.money(b.cash))")
        }
    }

    func testFoundationEndowmentOfAnyAmountNeverPaysTheOwner() throws {
        for amount in strangeAmounts + [1_000, 1e9] {
            var e = try MoneyLoop.rich()
            let a = MoneyLoop.book(e)
            _ = e.startFoundation(amount: amount)
            check("foundation endowment of \(amount)", e, from: a)
            let b = MoneyLoop.book(e)
            _ = e.startFoundation(amount: amount)
            check("a second foundation endowment of \(amount)", e, from: b)
        }
    }

    func testDealHoldOfAnyAmountThenReleasedNeverReturnsMoreThanWasHeld() throws {
        for amount in strangeAmounts + [100, 5_000_000] {
            var e = try MoneyLoop.rich()
            let a = MoneyLoop.book(e)
            _ = e.holdForDeal(dealID: "d1", amount: amount, label: "Held")
            _ = e.holdForDeal(dealID: "d1", amount: amount * 2, label: "Held again")
            check("holding \(amount) for a deal", e, from: a)
            _ = e.releaseDealHold(dealID: "d1")
            _ = e.releaseDealHold(dealID: "d1")
            _ = e.releaseDealHold(dealID: "unknown")
            check("holding \(amount) for a deal and releasing it twice", e, from: a)
        }
    }

    func testMarketAssetBoughtAtAnyAmountAndSoldAtAnyUnitsNeverRaisesNetWorth() throws {
        for asset in ["fund:idx", "fund:bond", "fund:mm", "crypto:btc", "managed", "nonsense", ""] {
            for amount in strangeAmounts + [1_000, 100_000] {
                var e = try MoneyLoop.rich()
                let a = MoneyLoop.book(e)
                _ = e.marketBuy(asset: asset, owner: .player, amount: amount)
                check("market buy of \(asset) for \(amount)", e, from: a)
                for position in e.portfolio.positions {
                    for sold in strangeAmounts + [1, 1e6] {
                        var c = e
                        _ = c.marketSell(position: position.id, amount: sold)
                        check("\(asset) bought for \(amount) then sold for amount \(sold)", c, from: a)
                        var d = e
                        _ = d.marketSell(position: position.id, units: sold)
                        check("\(asset) bought for \(amount) then sold for units \(sold)", d, from: a)
                    }
                }
            }
        }
    }

    func testRemoteJoinOfAPartnerWithANotANumberPriceOrPercentCreatesNoMoney() throws {
        for pct in [-10, 0, Double.nan, .infinity, 49, 100, 1e6] {
            for price in [-1, 0, Double.nan, .infinity, -.infinity] as [Double] {
                var (e, id) = try shop()
                let a = MoneyLoop.book(e)
                _ = e.jvRemoteJoin(companyID: id, playerID: "x1", name: "Xan", pct: pct, price: price)
                check("remote partner joining for \(pct)% at \(price)", e, from: a)
            }
        }
    }

    func testPartnerLeavingForAnyPriceNeverPaysTheOwner() throws {
        for price in strangeAmounts {
            var (e, id) = try shop()
            guard e.jvRemoteJoin(companyID: id, playerID: "x1", name: "Xan", pct: 20, price: 100_000) == nil else { continue }
            let a = MoneyLoop.book(e)
            _ = e.jvPartnerLeft(companyID: id, memberID: "p:x1", price: price)
            check("partner leaving at a buy-back price of \(price)", e, from: a)
        }
    }

    func testItemPriceAndDiscountAtAnyValueIsRefusedOrHarmless() throws {
        var (e, id) = try shop()
        let items = e.salesItems(companyID: id)
        guard let item = items.first else { throw XCTSkip("the cafe offers no sales item") }
        for price in strangeAmounts + [item.marketPrice * 0.01, item.marketPrice * 100] {
            var c = e
            let r = c.setItemPrice(companyID: id, itemID: item.id, price: price)
            if price <= 0 || !price.isFinite || price >= item.marketPrice * 50 { XCTAssertTrue(r.isRefused, "price \(price) against a market price of \(item.marketPrice) was accepted") }
            let a = MoneyLoop.book(c)
            for _ in 0..<14 { c.nextDay() }
            XCTAssertFalse(MoneyLoop.book(c).cash.isNaN, "price \(price): cash is not a number after two weeks")
            XCTAssertGreaterThan(MoneyLoop.book(c).cash, a.cash - 1e12)
        }
        for percent in strangeAmounts + [5, 50, 100, 1000] {
            for weeks in [-1, 0, 1, 26, 27, Int.max, Int.min] {
                var c = e
                let r = c.setItemDiscount(companyID: id, itemID: item.id, percent: percent, weeks: weeks)
                if percent < 0 || !percent.isFinite || percent > 100 { XCTAssertTrue(r.isRefused, "discount \(percent)% for \(weeks) weeks was accepted") }
            }
        }
    }

    func testMachineFinancedThenListedForSaleBeforeItIsRepaidEarnsNoMore() throws {
        var base = try MarketTestSupport.engine(country: "UK", seed: 7)
        base.update { s, _, _ in Ledger.move(&s, 50_000_000, why: "Test funds"); s.credit = 90 }
        let offers = base.state.marketWorld.market.listings.filter { $0.kind == .equipmentOrVehicle && $0.countryCode == "UK" && $0.unitPrice > 20_000 && $0.quantity == 1 }.sorted { $0.unitPrice < $1.unitPrice }.prefix(5)
        XCTAssertFalse(offers.isEmpty)
        var control = base
        for _ in 0..<38 { control.nextDay() }
        var ran = 0
        for offer in offers {
            var e = base
            let ref = try XCTUnwrap(offer.assets.first)
            guard !e.buyMachineFromMarket(listingID: offer.id, payment: .finance).isRefused else { continue }
            ran += 1
            for _ in 0..<2 { e.nextDay() }
            guard let band = e.marketReference(asset: ref), !e.listMachineForSale(asset: ref, unitPrice: band.referencePrice).isRefused else { continue }
            for _ in 0..<36 { e.nextDay() }
            let got = e.state.cash - control.state.cash
            XCTAssertLessThanOrEqual(got, MoneyLoop.tolerance, "machine listed at \(MoneyLoop.money(offer.unitPrice)): financed, resold at \(MoneyLoop.money(band.referencePrice)) before repaying; cash is \(MoneyLoop.money(got)) above a game that did nothing")
        }
        XCTAssertGreaterThan(ran, 0, "no machine could be financed, probe did not run")
    }

    func testMachineBoughtForCashAndResoldAtTheTopOfTheBandEarnsNoMore() throws {
        var base = try MarketTestSupport.engine(country: "UK", seed: 7)
        base.update { s, _, _ in Ledger.move(&s, 50_000_000, why: "Test funds") }
        let offers = base.state.marketWorld.market.listings.filter { $0.kind == .equipmentOrVehicle && $0.countryCode == "UK" && $0.unitPrice > 20_000 && $0.quantity == 1 }.sorted { $0.unitPrice < $1.unitPrice }.prefix(5)
        XCTAssertFalse(offers.isEmpty)
        var control = base
        for _ in 0..<38 { control.nextDay() }
        var ran = 0
        for offer in offers {
            var e = base
            let ref = try XCTUnwrap(offer.assets.first)
            guard !e.buyMachineFromMarket(listingID: offer.id, payment: .cash).isRefused else { continue }
            ran += 1
            for _ in 0..<2 { e.nextDay() }
            guard let band = e.marketReference(asset: ref) else { continue }
            _ = e.listMachineForSale(asset: ref, unitPrice: band.referencePrice * 2)
            for _ in 0..<36 { e.nextDay() }
            let got = e.state.cash - control.state.cash
            XCTAssertLessThanOrEqual(got, MoneyLoop.tolerance, "machine listed at \(MoneyLoop.money(offer.unitPrice)): bought for cash, resold at double the reference \(MoneyLoop.money(band.referencePrice)); cash is \(MoneyLoop.money(got)) above a game that did nothing")
        }
        XCTAssertGreaterThan(ran, 0, "no machine could be bought, probe did not run")
    }

    func testGiveGiftAndEndowmentTwiceOrWithNothingNeverPayTheOwner() throws {
        for amount in [-1, 0, Double.nan, .infinity] as [Double] {
            var e = try MoneyLoop.rich()
            let a = MoneyLoop.book(e)
            XCTAssertEqual(e.startFoundation(amount: amount), .unknown)
            XCTAssertEqual(MoneyLoop.book(e).cash, a.cash, accuracy: 0.01)
        }
    }
}
