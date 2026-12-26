import XCTest
import GameCore
@testable import Finance
import PlayerMarket
@testable import Businesses
@testable import Simulation

final class PlayerMarketScreenReadsTests: XCTestCase {
    private let bread = MarketTestSupport.bread

    private func engineWithCafe() throws -> (GameEngine, Int) {
        var e = try MarketTestSupport.engine(country: "UK", seed: 7)
        guard case .success(let id) = e.startCompany(tradeID: "cafe", cityID: e.state.player.cityID) else { throw SetupFailure("no cafe") }
        e.update { s, d, _ in _ = CompanySetup.quickSetupReport(&s, companyID: id, data: d, options: CompanySetup.SetupOptions(optionalEquipment: true)) }
        return (e, id)
    }

    func testRowsShowDeliveryTimeAndShippingToTheHomeCountry() throws {
        let e = try MarketTestSupport.engine()
        let home = try XCTUnwrap(e.marketListings(kind: .goods, countryCode: "NO").first)
        XCTAssertEqual(home.deliveryDays, GoodsMarket.rules.deliveryDays)
        XCTAssertEqual(home.shippingPerUnit, 0)
        XCTAssertFalse(home.unitName.isEmpty)
        XCTAssertNotNil(home.good)
        let abroad = try XCTUnwrap(e.marketListings(kind: .equipmentOrVehicle, countryCode: "SE").first)
        XCTAssertGreaterThanOrEqual(abroad.deliveryDays, 3)
        XCTAssertGreaterThan(abroad.shippingPerUnit, 0)
    }

    func testBuyQuoteMatchesThePurchaseAndExplainsRefusals() throws {
        var e = try MarketTestSupport.engine()
        let offer = try XCTUnwrap(e.firstListing(of: bread, country: "SE"))
        let quote = try XCTUnwrap(e.marketBuyQuote(listingID: offer.id, quantity: 20))
        XCTAssertNil(quote.refusal)
        XCTAssertEqual(quote.quantity, 20)
        let before = e.state.cash
        XCTAssertFalse(e.buyFromMarket(listingID: offer.id, quantity: 20).isRefused)
        XCTAssertEqual(before - e.state.cash, quote.total, accuracy: 0.01)
        XCTAssertEqual(quote.shipping, MarketTestSupport.world(e).shippingPaid, accuracy: 0.01)

        var poor = try MarketTestSupport.engine()
        poor.update { s, _, _ in Ledger.move(&s, -s.cash, why: "Spent") }
        let poorOffer = try XCTUnwrap(poor.firstListing(of: bread, country: "NO"))
        let refused = try XCTUnwrap(poor.marketBuyQuote(listingID: poorOffer.id, quantity: 5)?.refusal)
        XCTAssertTrue(refused.contains("account"))
        XCTAssertEqual(poor.state.cash, 0, accuracy: 0.01, "asking never spends")
    }

    func testTheListingRowOfAnImportPromisesNoFreightAndItsRealArrival() throws {
        var e = try MarketTestSupport.engine()
        let offer = try XCTUnwrap(e.firstListing(of: bread, country: "SE"))
        let row = try XCTUnwrap(e.marketListingRow(offer.id))
        XCTAssertEqual(row.shippingPerUnit, 0)
        let quote = try XCTUnwrap(e.marketBuyQuote(listingID: offer.id, quantity: 3))
        XCTAssertFalse(e.buyFromMarket(listingID: offer.id, quantity: 3).isRefused)
        XCTAssertEqual(e.marketDeliveries().first?.daysLeft, quote.deliveryDays)
        XCTAssertEqual(row.deliveryDays, quote.deliveryDays)
    }

    func testSellableGoodsShrinkWhenListed() throws {
        var e = try MarketTestSupport.engine()
        XCTAssertTrue(e.marketSellableGoods().isEmpty)
        e.giveStock(bread, 100)
        let first = try XCTUnwrap(e.marketSellableGoods().first)
        XCTAssertEqual(first.quantity, 100)
        XCTAssertNil(first.block)
        XCTAssertEqual(first.countryCode, "NO")
        _ = e.listGoodsForSale(good: bread, quantity: 40, unitPrice: first.band.referencePrice)
        XCTAssertEqual(e.marketSellableGoods().first?.quantity, 60)
    }

    func testOwnedMachinesShowOnlyMachinesNotInUseWithAttachTargets() throws {
        var (e, id) = try engineWithCafe()
        XCTAssertTrue(e.marketOwnedMachines().isEmpty)
        let installed = try XCTUnwrap(e.state.holdings.used(by: id, kind: .equipment).first { $0.detail["line"]?.string != "fit" && $0.detail["u"] != nil })
        XCTAssertFalse(e.detachFromBusiness(installed.ref).isRefused)
        let machine = try XCTUnwrap(e.marketOwnedMachines().first { $0.ref == installed.ref })
        XCTAssertEqual(machine.state, .idle)
        XCTAssertNotNil(machine.band)
        XCTAssertTrue(machine.attachTargets.contains { $0.id == id })
        XCTAssertFalse(e.attachToBusiness(machine.ref, companyID: id).isRefused)
        XCTAssertNil(e.marketOwnedMachines().first { $0.ref == installed.ref })
    }

    func testMachinesAtWorkAreCountedApartFromTheOnesToSell() throws {
        var (e, id) = try engineWithCafe()
        let before = e.marketWorkingMachines()
        XCTAssertGreaterThan(before.count, 0)
        XCTAssertEqual(before.companyIDs, [id])
        let installed = try XCTUnwrap(e.state.holdings.used(by: id, kind: .equipment).first { $0.detail["line"]?.string != "fit" && $0.detail["u"] != nil })
        XCTAssertFalse(e.detachFromBusiness(installed.ref).isRefused)
        XCTAssertEqual(e.marketWorkingMachines().count, before.count - 1)
        XCTAssertEqual(e.marketOwnedMachines().count, 1)
    }

    func testBoughtMachineArrivesBeforeItCanBePutToWork() throws {
        var (e, id) = try engineWithCafe()
        let offer = try XCTUnwrap(e.state.marketWorld.market.listings.first { $0.kind == .equipmentOrVehicle && $0.countryCode == "UK" && $0.seller != e.state.playerOwner })
        XCTAssertFalse(e.buyFromMarket(listingID: offer.id).isRefused)
        let bought = try XCTUnwrap(offer.assets.first)
        guard case .inTransit(let days) = try XCTUnwrap(e.marketOwnedMachines().first { $0.ref == bought }).state else { return XCTFail("not in transit") }
        XCTAssertGreaterThanOrEqual(days, 1)
        XCTAssertEqual(e.marketDeliveries().count, 1)
        e.nextDay()
        e.nextDay()
        XCTAssertTrue(e.marketDeliveries().isEmpty)
        XCTAssertEqual(try XCTUnwrap(e.marketOwnedMachines().first { $0.ref == bought }).state, .idle)
        _ = id
    }

    func testBusinessesAreSellableWithWhatMoves() throws {
        var (e, id) = try engineWithCafe()
        let sellable = try XCTUnwrap(e.marketSellableBusinesses().first { $0.companyID == id })
        XCTAssertGreaterThan(sellable.machineCount, 0)
        XCTAssertNil(sellable.block)
        XCTAssertEqual(try XCTUnwrap(e.marketSellMoves(companyID: id)).machines.count, sellable.machineCount)
        let listing = try XCTUnwrap(e.listBusinessForSale(companyID: id, price: sellable.band.referencePrice).listingID)
        let moves = try XCTUnwrap(e.marketBusinessMoves(listingID: listing))
        XCTAssertEqual(moves.machines.count, sellable.machineCount)
        XCTAssertEqual(moves.businessName, e.state.company(id)?.name)
        XCTAssertEqual(e.myMarketListings().first?.businessCompanyID, id)
        XCTAssertNotNil(e.marketSellableBusinesses().first { $0.companyID == id }?.block, "already listed")
    }

    func testRentedBuildingShowsAsALease() throws {
        var e = try MarketTestSupport.engine(country: "UK", seed: 7)
        let offer = try XCTUnwrap(e.state.marketWorld.market.listings.first { $0.kind == .buildingForRent && $0.countryCode == "UK" })
        XCTAssertFalse(e.rentFromMarket(listingID: offer.id).isRefused)
        let lease = try XCTUnwrap(e.marketLeases().first)
        XCTAssertTrue(lease.iAmTenant)
        XCTAssertEqual(lease.monthlyRent, offer.unitPrice, accuracy: 0.01)
        XCTAssertEqual(lease.termMonths, offer.leaseTermMonths)
    }

    func testListingFigures() throws {
        let e = try MarketTestSupport.engine()
        XCTAssertEqual(e.marketFeeRate, 0.03)
        XCTAssertEqual(e.marketSaleFee(on: 1000), 30)
        XCTAssertEqual(e.marketListingDays, 28)
        let row = try XCTUnwrap(e.marketListings(kind: .goods, countryCode: "NO").first)
        XCTAssertEqual(e.marketListingRow(row.id)?.title, row.title)
        XCTAssertNil(e.marketListingRow(-1))
    }

    func testSmallPricesKeepTheirPence() throws {
        let e = try MarketTestSupport.engine(country: "UK")
        let currency = e.homeCurrency
        XCTAssertEqual(currency.unitPrice(0.6 * currency.rate), "\u{00A3}0.60")
        XCTAssertEqual(currency.unitPrice(12.345 * currency.rate), "\u{00A3}12.35")
        XCTAssertEqual(currency.unitPrice(1234 * currency.rate), currency.amount(1234 * currency.rate))
        XCTAssertEqual(currency.unitPrice(0), "\u{00A3}0.00")
    }

    func testCountryChoicesAreNamed() throws {
        let e = try MarketTestSupport.engine()
        XCTAssertTrue(e.marketCountryChoices.contains { $0.code == "NO" && !$0.name.isEmpty })
        XCTAssertEqual(e.marketHomeCountryCode, "NO")
    }
}
