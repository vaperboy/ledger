import XCTest
import GameCore
import Businesses
import PlayerMarket
import ComputerPlayers
@testable import Simulation

final class ComputerPlayerWorldTests: XCTestCase {
    private static func withoutOffer(_ market: MarketState, _ code: String, _ catalog: MarketCatalog, _ today: Int) -> [GoodID] {
        let offered = Set(market.listings.filter { $0.kind == .goods && $0.countryCode == code && $0.isLive(on: today) }.compactMap(\.good))
        return catalog.essentialGoods.filter { !offered.contains($0) }
    }

    private func advanceWeek(_ e: inout GameEngine) {
        e.update { s, d, _ in
            s.week += 1
            PlayerMarketWeek.run(&s, data: d)
        }
    }

    func testFortySixComputerPlayersOwnStockMachinesVehiclesAndBuildings() throws {
        let e = try MarketTestSupport.engine()
        XCTAssertEqual(e.computerPlayerCount, 46)
        let world = e.state.marketWorld
        XCTAssertTrue(world.seeded)
        for index in 1...2 {
            let owner = OwnerRef.player("cp-NO-\(index)")
            XCTAssertFalse(e.state.holdings.held(by: owner, kind: .stockLot).isEmpty)
            XCTAssertFalse(e.state.holdings.held(by: owner, kind: .equipment).isEmpty)
            XCTAssertFalse(e.state.holdings.held(by: owner, kind: .vehicle).isEmpty)
            XCTAssertFalse(e.state.holdings.held(by: owner, kind: .building).isEmpty)
            XCTAssertGreaterThan(world.computerCash["cp-NO-\(index)"] ?? 0, 0)
        }
    }

    func testTheSeededWorldIsTheSameForTheSameSeed() throws {
        let a = try MarketTestSupport.engine(seed: 5)
        let b = try MarketTestSupport.engine(seed: 5)
        XCTAssertEqual(a.state.marketWorld, b.state.marketWorld)
    }

    func testEveryCountryHasAFairOfferOfEveryEssentialGoodFromTheFirstWeek() throws {
        let e = try MarketTestSupport.engine()
        let catalog = MarketCatalog(state: e.state, data: e.data)
        let world = e.state.marketWorld
        for code in catalog.countryCodes {
            let missing = Self.withoutOffer(world.market, code, catalog, e.state.marketToday)
            XCTAssertTrue(missing.isEmpty, "\(code) \(missing)")
        }
    }

    func testTheFillerSellerHasAShownNameAndIsNotMadeUpAsAPerson() throws {
        var e = try MarketTestSupport.engine()
        let cement = MarketTestSupport.cement
        e.update { s, d, _ in
            var world = s.marketWorld
            world.market.listings.removeAll { $0.kind == .goods && $0.good == cement && $0.countryCode == "NO" }
            s.marketWorld = world
            s.refreshImportOffers(world: &world, catalog: MarketCatalog(state: s, data: d))
            s.marketWorld = world
        }
        let offer = try XCTUnwrap(e.firstListing(of: cement, country: "NO"))
        XCTAssertEqual(offer.seller, MarketFiller.owner)
        let row = try XCTUnwrap(e.marketListings(kind: .goods, countryCode: "NO").first { $0.id == offer.id })
        XCTAssertEqual(row.sellerName, "Government imports")
    }

    func testEveryComputerSellerInTheMarketIsShownAsGovernmentImports() throws {
        let e = try MarketTestSupport.engine()
        let rows = e.computerLeaderboardRows()
        XCTAssertEqual(rows.count, 46)
        XCTAssertFalse(rows.contains { $0.playerID == "cp-market" })
        XCTAssertTrue(rows.allSatisfy { !$0.name.isEmpty && $0.netWorth > 0 })
        for kind in [ListingKind.goods, .equipmentOrVehicle] {
            for listing in e.marketListings(kind: kind) where !listing.isMine {
                let seller = try XCTUnwrap(e.state.marketWorld.market.listing(listing.id)?.seller)
                if kind == .goods && ComputerLandlords.isWholesaler(seller) {
                    XCTAssertEqual(listing.sellerName, ComputerLandlords.wholesalerName(seller, countries: e.data.countries))
                    XCTAssertEqual(listing.sellerKind, .player)
                } else {
                    XCTAssertEqual(listing.sellerName, listing.good.map(ServiceHelp.isService) == true ? "Government help desk" : "Government imports")
                    XCTAssertEqual(listing.sellerKind, .government)
                }
            }
        }
        XCTAssertEqual(e.computerLeaderboardRows(countryCode: "NO").map(\.playerID), ["cp-NO-1", "cp-NO-2"])
    }

    func testTheFillerOffersWhatEveryoneElseHasSoldOut() throws {
        var e = try MarketTestSupport.engine()
        let cement = MarketTestSupport.cement
        e.update { s, d, _ in
            var world = s.marketWorld
            world.market.listings.removeAll { $0.kind == .goods && $0.good == cement && $0.countryCode == "NO" }
            s.marketWorld = world
            s.refreshImportOffers(world: &world, catalog: MarketCatalog(state: s, data: d))
            s.marketWorld = world
        }
        let offer = try XCTUnwrap(e.firstListing(of: cement, country: "NO"))
        XCTAssertEqual(offer.seller, MarketFiller.owner)
        let band = try XCTUnwrap(e.marketReference(good: cement, countryCode: "NO"))
        XCTAssertEqual(offer.unitPrice, GoodsMarket.landedPrice(cement, band.referencePrice), accuracy: 0.01)
        XCTAssertFalse(e.buyFromMarket(listingID: offer.id, quantity: 2).isRefused)
    }

    func testAYearOfWeeklyRunsKeepsEveryEssentialGoodOfferedPricesInBandAndMoneyAddingUp() throws {
        var e = try MarketTestSupport.engine()
        let catalog = MarketCatalog(state: e.state, data: e.data)
        var world = e.state.marketWorld
        var bought = 0
        let playerStart = e.state.cash
        let startMoney = MarketTestSupport.computerCash(world) + MarketTestSupport.sinks(world)
        var playerSpent = 0.0
        for week in 1...52 {
            advanceWeek(&e)
            if week % 4 == 0 {
                let code = ["NO", "SE", "DE"][week / 4 % 3]
                let good = catalog.essentialGoods[week % catalog.essentialGoods.count]
                if let offer = e.firstListing(of: good, country: code) {
                    let before = e.state.cash
                    if !e.buyFromMarket(listingID: offer.id, quantity: min(offer.quantity, 500)).isRefused { bought += 1 }
                    playerSpent += before - e.state.cash
                }
            }
            world = e.state.marketWorld
            let today = e.state.marketToday
            for code in catalog.countryCodes {
                let missing = Self.withoutOffer(world.market, code, catalog, today)
                XCTAssertTrue(missing.isEmpty, "week \(week) \(code) \(missing)")
            }
            for listing in world.market.listings where listing.isLive(on: today) {
                guard let base = e.state.marketBasePrice(of: listing, catalog: catalog) else { continue }
                let reference = world.market.bandReference(for: listing, basePrice: base)
                XCTAssertTrue(PriceBand.contains(listing.unitPrice, reference: reference), "week \(week) listing \(listing.id) \(listing.unitPrice) vs \(reference)")
            }
        }
        XCTAssertGreaterThan(bought, 5)
        XCTAssertGreaterThan(world.market.trades.count, 0)
        let end = MarketTestSupport.computerCash(world) + MarketTestSupport.sinks(world)
        XCTAssertEqual(end - startMoney, playerSpent, accuracy: 1, "what the player paid is what the computer players and the fee and shipping sinks gained")
        XCTAssertEqual(playerStart - e.state.cash, playerSpent, accuracy: 1)
        XCTAssertTrue(world.computerCash.values.allSatisfy { $0 >= -0.01 })
    }

    func testListingsAreRenewedOrRelistedSoNoOfferRunsOut() throws {
        var e = try MarketTestSupport.engine()
        for _ in 0..<12 { advanceWeek(&e) }
        let today = e.state.marketToday
        let live = e.state.marketWorld.market.listings.filter { $0.isLive(on: today) && $0.seller.computerID.hasPrefix("cp-NO") }
        XCTAssertGreaterThan(live.count, 30)
        XCTAssertTrue(live.allSatisfy { $0.expiresOnDay > today })
    }
}
