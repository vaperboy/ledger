import XCTest
import GameCore
import PlayerMarket
@testable import Businesses
@testable import Simulation

final class GovernmentMachineShopQuantityTests: XCTestCase {
    private func engineWithCafe() throws -> (GameEngine, Int) {
        var e = try MarketTestSupport.engine(country: "UK", seed: 7)
        guard case .success(let id) = e.startCompany(tradeID: "cafe", cityID: e.state.player.cityID) else { throw SetupFailure("no cafe") }
        e.update { s, d, _ in _ = CompanySetup.quickSetupReport(&s, companyID: id, data: d, options: CompanySetup.SetupOptions(optionalEquipment: true)) }
        return (e, id)
    }

    private func shopRow(_ e: inout GameEngine) throws -> MarketListingRow {
        let offers = e.machineOffers(tradeID: "cafe", equipmentID: "esp", countryCode: "UK")
        return try XCTUnwrap(offers.first { $0.isShopStock })
    }

    private func heldModels(_ e: GameEngine, _ key: String) -> Int {
        (e.state.holdings.held(by: e.state.playerOwner, kind: .equipment) + e.state.holdings.held(by: e.state.playerOwner, kind: .vehicle))
            .filter { $0.usedBy == nil && $0.detail[MarketHoldingDetail.model]?.string == key }.count
    }

    private func idleMachine(_ e: GameEngine) throws -> AssetRef {
        try XCTUnwrap(e.state.holdings.held(by: e.state.playerOwner, kind: .equipment).first { $0.usedBy == nil }).ref
    }

    private func shopListings(_ e: GameEngine, _ key: String) -> [Listing] {
        e.state.marketWorld.market.listings.filter { $0.kind == .equipmentOrVehicle && $0.seller == MarketFiller.owner && $0.good?.rawValue == key && $0.countryCode == "UK" }
    }

    func testTheShopRowIsOneCardMarkedAsStockWithAnOrderLimit() throws {
        var (e, _) = try engineWithCafe()
        let row = try shopRow(&e)
        XCTAssertTrue(row.isShopStock)
        XCTAssertEqual(row.buyableCount, GovernmentMachineShop.maxPerOrder)
        XCTAssertEqual(e.machineGroup(of: row.id), [row.id])
    }

    func testBuyingThreeGivesThreeMachinesChargesThreeTimesThePriceAndKeepsTheShopStocked() throws {
        var (e, _) = try engineWithCafe()
        let row = try shopRow(&e)
        let key = try XCTUnwrap(row.good?.rawValue)
        let before = e.state.cash
        let held = heldModels(e, key)
        XCTAssertFalse(e.buyMachines(listingID: row.id, quantity: 3).isRefused)
        XCTAssertEqual(heldModels(e, key), held + 3)
        XCTAssertEqual(before - e.state.cash, row.unitPrice * 3, accuracy: 0.05)
        XCTAssertEqual(shopListings(e, key).count, 1)
        XCTAssertEqual(shopListings(e, key).first?.unitPrice, row.unitPrice)
    }

    func testBuyingOneStillWorksAndTheNextCardIsTheSameUnitPrice() throws {
        var (e, _) = try engineWithCafe()
        let row = try shopRow(&e)
        let key = try XCTUnwrap(row.good?.rawValue)
        XCTAssertFalse(e.buyMachines(listingID: row.id, quantity: 1).isRefused)
        XCTAssertEqual(shopListings(e, key).first?.unitPrice, row.unitPrice)
    }

    func testTheRoomInTheBusinessLimitsTheOrderAndNothingIsChargedWhenRefused() throws {
        var (e, _) = try engineWithCafe()
        let row = try shopRow(&e)
        let key = try XCTUnwrap(row.good?.rawValue)
        let before = e.state.cash
        XCTAssertTrue(e.buyMachines(listingID: row.id, quantity: 4, room: 2).isRefused)
        XCTAssertEqual(e.state.cash, before)
        XCTAssertEqual(heldModels(e, key), 0)
        XCTAssertEqual(e.machineBuyLimit(listingID: row.id, room: 2), 2)
        XCTAssertFalse(e.buyMachines(listingID: row.id, quantity: 2, room: 2).isRefused)
        XCTAssertEqual(heldModels(e, key), 2)
    }

    func testMoreThanTheCashRefusesWithoutChangingAnything() throws {
        var (e, _) = try engineWithCafe()
        let row = try shopRow(&e)
        let key = try XCTUnwrap(row.good?.rawValue)
        e.update { s, _, _ in s.cash = row.unitPrice * 2.5 }
        XCTAssertEqual(e.machineBuyLimit(listingID: row.id), 2)
        let before = e.state.cash
        XCTAssertTrue(e.buyMachines(listingID: row.id, quantity: 3).isRefused)
        XCTAssertEqual(e.state.cash, before)
        XCTAssertEqual(heldModels(e, key), 0)
    }

    func testMoreThanTheOrderLimitAndZeroAreRefused() throws {
        var (e, _) = try engineWithCafe()
        let row = try shopRow(&e)
        XCTAssertTrue(e.buyMachines(listingID: row.id, quantity: GovernmentMachineShop.maxPerOrder + 1).isRefused)
        XCTAssertTrue(e.buyMachines(listingID: row.id, quantity: 0).isRefused)
    }

    func testIdenticalPlayerMachinesGroupAndCanBeBoughtUpToHowManyAreListed() throws {
        var (e, _) = try engineWithCafe()
        let row = try shopRow(&e)
        let key = try XCTUnwrap(row.good?.rawValue)
        let seller = OwnerRef.player("cp-UK-2")
        var ids: [Int] = []
        e.update { s, d, _ in
            let catalog = MarketCatalog(state: s, data: d)
            var world = s.marketWorld
            s.ensureComputerPlayers(world: &world, catalog: catalog)
            let source = world.market.listing(row.id)!.assets[0]
            for _ in 0..<3 {
                let record = s.holdings.record(source)!
                let ref = s.addHolding(.equipment, owner: seller, detail: record.detail)
                s.setBuildingDetail(ref, MachineDetail.unit, .number(Double(ref.id)))
                let request = ListingRequest(seller: seller, kind: .equipmentOrVehicle, countryCode: "UK", assets: [ref], unitPrice: row.unitPrice)
                if case .success(let id) = s.marketList(request, world: &world, catalog: catalog) { ids.append(id) }
            }
            s.marketWorld = world
        }
        XCTAssertEqual(ids.count, 3)
        let grouped = e.marketListings(kind: .equipmentOrVehicle, countryCode: "UK").first { !$0.isShopStock && $0.good?.rawValue == key }
        let card = try XCTUnwrap(grouped)
        XCTAssertEqual(card.quantity, 3)
        XCTAssertEqual(card.groupIDs, ids.sorted())
        XCTAssertEqual(card.buyableCount, 3)
        XCTAssertTrue(e.buyMachines(listingID: card.id, quantity: 4).isRefused)
        let before = e.state.cash
        XCTAssertFalse(e.buyMachines(listingID: card.id, quantity: 2).isRefused)
        XCTAssertEqual(before - e.state.cash, row.unitPrice * 2, accuracy: 0.05)
        XCTAssertEqual(heldModels(e, key), 2)
        let left = e.marketListings(kind: .equipmentOrVehicle, countryCode: "UK").first { !$0.isShopStock && $0.good?.rawValue == key }
        XCTAssertEqual(left?.quantity, 1)
    }

    func testRepricingYourOwnListingStaysInsideTheBand() throws {
        var (e, _) = try engineWithCafe()
        let row = try shopRow(&e)
        XCTAssertFalse(e.buyMachines(listingID: row.id, quantity: 1).isRefused)
        for _ in 0..<6 { e.nextDay() }
        let ref = try idleMachine(e)
        let listed = e.listMachineForSale(asset: ref, unitPrice: row.unitPrice)
        let id = try XCTUnwrap(listed.listingID)
        XCTAssertFalse(e.repriceMarketListing(id, unitPrice: row.unitPrice * 1.2).isRefused)
        XCTAssertEqual(e.state.marketWorld.market.listing(id)?.unitPrice ?? 0, row.unitPrice * 1.2, accuracy: 0.01)
        XCTAssertTrue(e.repriceMarketListing(id, unitPrice: row.unitPrice * 10).isRefused)
        XCTAssertTrue(e.repriceMarketListing(id, unitPrice: 0).isRefused)
        XCTAssertEqual(e.state.marketWorld.market.listing(id)?.unitPrice ?? 0, row.unitPrice * 1.2, accuracy: 0.01)
        XCTAssertTrue(e.repriceMarketListing(row.id, unitPrice: row.unitPrice).isRefused)
    }

    func testYourOwnListingAppearsAmongTheOffersAsMine() throws {
        var (e, _) = try engineWithCafe()
        let row = try shopRow(&e)
        XCTAssertFalse(e.buyMachines(listingID: row.id, quantity: 1).isRefused)
        for _ in 0..<6 { e.nextDay() }
        let ref = try idleMachine(e)
        XCTAssertFalse(e.listMachineForSale(asset: ref, unitPrice: row.unitPrice).isRefused)
        let rows = e.marketListings(kind: .equipmentOrVehicle, countryCode: "UK")
        XCTAssertTrue(rows.contains { $0.isMine })
    }
}
