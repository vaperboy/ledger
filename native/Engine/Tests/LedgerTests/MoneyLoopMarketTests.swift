import XCTest
import GameCore
import Countries
import Finance
import PlayerMarket
@testable import Businesses
@testable import Simulation

final class MoneyLoopMarketTests: XCTestCase {
    private func days(_ e: inout GameEngine, _ n: Int) { for _ in 0..<n { e.nextDay() } }

    func testGoodsBoughtFromComputersAndRelistedAtTheTopOfTheBandNeverEarnMore() throws {
        let base = try MarketTestSupport.engine(country: "NO", seed: 11)
        let goods = Array(Set(base.state.marketWorld.market.listings.filter { $0.kind == .goods && $0.seller != base.state.playerOwner && $0.countryCode == "NO" }.compactMap(\.good)).sorted { $0.rawValue < $1.rawValue }.prefix(12))
        XCTAssertFalse(goods.isEmpty)
        var control = base
        days(&control, 35)
        for good in goods {
            var e = base
            guard let offer = e.firstListing(of: good, country: "NO"), let band = e.marketReference(good: good, countryCode: "NO") else { continue }
            let qty = min(offer.quantity, 300)
            let worth0 = e.netWorth.total
            let cash0 = e.state.cash
            guard !e.buyFromMarket(listingID: offer.id, quantity: qty).isRefused else { continue }
            let paid = cash0 - e.state.cash
            XCTAssertLessThanOrEqual(e.netWorth.total, worth0 + MoneyLoop.tolerance, "\(good.rawValue): paid \(MoneyLoop.money(paid)) at \(MoneyLoop.money(offer.unitPrice)) each (reference \(MoneyLoop.money(band.referencePrice))), net worth rose \(MoneyLoop.money(e.netWorth.total - worth0)) on the spot")
            days(&e, 3)
            let held = e.stock(good)
            if held > 0 { _ = e.listGoodsForSale(good: good, quantity: held, unitPrice: band.highestPrice) }
            days(&e, 32)
            let got = e.state.cash - control.state.cash + paid
            XCTAssertLessThanOrEqual(got, paid + MoneyLoop.tolerance, "\(good.rawValue): paid \(MoneyLoop.money(paid)), got back \(MoneyLoop.money(got)) after relisting at the top of the band \(MoneyLoop.money(band.highestPrice))")
        }
    }

    func testAssetsBoughtFromComputersAndRelistedNeverEarnMore() throws {
        let base = try MarketTestSupport.engine(country: "UK", seed: 7)
        var control = base
        days(&control, 35)
        let kinds: [ListingKind] = [.equipmentOrVehicle, .buildingForSale, .plot]
        for kind in kinds {
            let offers = base.state.marketWorld.market.listings.filter { $0.kind == kind && $0.seller != base.state.playerOwner && $0.countryCode == "UK" && $0.assets.count == 1 }.sorted { $0.id < $1.id }.prefix(6)
            if kind == .equipmentOrVehicle { XCTAssertFalse(offers.isEmpty, "no equipment listings to probe") }
            for offer in offers {
                var e = base
                let ref = offer.assets[0]
                let worth0 = e.netWorth.total
                let cash0 = e.state.cash
                guard !e.buyFromMarket(listingID: offer.id).isRefused else { continue }
                let paid = cash0 - e.state.cash
                let nw = e.netWorth.total
                XCTAssertLessThanOrEqual(nw, worth0 + MoneyLoop.tolerance, "\(kind) \(ref.id): paid \(MoneyLoop.money(paid)), net worth rose \(MoneyLoop.money(nw - worth0)) on the spot")
                days(&e, 3)
                guard let band = e.marketReference(asset: ref) else { continue }
                var listed = e.listBuildingForSale(building: ref, price: band.highestPrice)
                if kind == .equipmentOrVehicle { listed = e.listMachineForSale(asset: ref, unitPrice: band.highestPrice) }
                if kind == .plot { listed = e.listPlotForSale(plot: ref, price: band.highestPrice) }
                if listed.isRefused { continue }
                days(&e, 32)
                let got = e.state.cash - control.state.cash + paid
                XCTAssertLessThanOrEqual(got, paid + MoneyLoop.tolerance, "\(kind) \(ref.id): paid \(MoneyLoop.money(paid)), got back \(MoneyLoop.money(got)) after listing at the top of the band \(MoneyLoop.money(band.highestPrice))")
            }
        }
    }

    func testListingOutsideTheBandIsRefusedForEveryKind() throws {
        var e = try MarketTestSupport.engine(country: "UK", seed: 7)
        e.giveStock(MarketTestSupport.bread, 100, country: "UK")
        let band = try XCTUnwrap(e.marketReference(good: MarketTestSupport.bread, countryCode: "UK"))
        for price in [band.highestPrice * 1.01, band.highestPrice * 10, 1e12, -5, 0, Double.nan, Double.infinity] {
            XCTAssertTrue(e.listGoodsForSale(good: MarketTestSupport.bread, quantity: 10, unitPrice: price, countryCode: "UK").isRefused, "a listing at \(price) against a top of \(band.highestPrice) was accepted")
        }
    }

    func testBuyingYourOwnListingBackIsRefusedAndPaysNothing() throws {
        var e = try MarketTestSupport.engine(country: "NO", seed: 11)
        e.giveStock(MarketTestSupport.bread, 100)
        let band = try XCTUnwrap(e.marketReference(good: MarketTestSupport.bread, countryCode: "NO"))
        let id = try XCTUnwrap(e.listGoodsForSale(good: MarketTestSupport.bread, quantity: 50, unitPrice: band.lowestPrice, countryCode: "NO").listingID)
        let a = MoneyLoop.book(e)
        XCTAssertTrue(e.buyFromMarket(listingID: id).isRefused)
        MoneyLoop.noGain("buying back own listing", from: a, to: MoneyLoop.book(e))
    }

    func testBuyingNegativeOrHugeQuantityPaysNothing() throws {
        var e = try MarketTestSupport.engine(country: "NO", seed: 11)
        let offer = try XCTUnwrap(e.firstListing(of: MarketTestSupport.bread, country: "NO"))
        let a = MoneyLoop.book(e)
        _ = e.buyFromMarket(listingID: offer.id, quantity: -50)
        _ = e.buyFromMarket(listingID: offer.id, quantity: 0)
        _ = e.buyFromMarket(listingID: offer.id, quantity: Int.max)
        let b = MoneyLoop.book(e)
        XCTAssertLessThanOrEqual(b.cash, a.cash + MoneyLoop.tolerance, "buying with a negative, zero or huge quantity moved cash from \(MoneyLoop.money(a.cash)) to \(MoneyLoop.money(b.cash))")
        XCTAssertEqual(e.stock(MarketTestSupport.bread), 0)
    }

    func testWithdrawingAListingTwiceReturnsStockOnce() throws {
        var e = try MarketTestSupport.engine(country: "NO", seed: 11)
        e.giveStock(MarketTestSupport.bread, 100)
        let band = try XCTUnwrap(e.marketReference(good: MarketTestSupport.bread, countryCode: "NO"))
        let id = try XCTUnwrap(e.listGoodsForSale(good: MarketTestSupport.bread, quantity: 100, unitPrice: band.referencePrice).listingID)
        _ = e.withdrawMarketListing(id)
        _ = e.withdrawMarketListing(id)
        XCTAssertEqual(e.stock(MarketTestSupport.bread), 100, "stock after withdrawing the same listing twice")
    }

    func testRenewingAListingRepeatedlyIsNotAFreeLoop() throws {
        var e = try MarketTestSupport.engine(country: "NO", seed: 11)
        e.giveStock(MarketTestSupport.bread, 100)
        let band = try XCTUnwrap(e.marketReference(good: MarketTestSupport.bread, countryCode: "NO"))
        let id = try XCTUnwrap(e.listGoodsForSale(good: MarketTestSupport.bread, quantity: 100, unitPrice: band.referencePrice).listingID)
        let a = MoneyLoop.book(e)
        for _ in 0..<20 { _ = e.renewMarketListing(id) }
        MoneyLoop.noGain("renewing a listing twenty times", from: a, to: MoneyLoop.book(e))
    }
}
