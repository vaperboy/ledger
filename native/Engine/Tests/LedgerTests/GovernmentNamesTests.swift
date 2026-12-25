import XCTest
import GameCore
import Countries
import Finance
@testable import Businesses
import PlayerMarket
import ComputerPlayers
@testable import Simulation

final class GovernmentNamesTests: XCTestCase {
    private let governmentNames: Set<String> = [ComputerLandlords.governmentImportsName, ComputerLandlords.governmentName, ComputerLandlords.stateFundName]

    private func supplierGame() throws -> (GameEngine, Int) {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "T", seed: 61, computerPlayers: .full)
        e.update { s, _, _ in Ledger.move(&s, 2_000_000_000, why: "Test funds"); s.rest["ldr"] = nil }
        let id = ScenarioTests.start(&e, "cafe")
        _ = e.openCompany(companyID: id)
        e.update { s, _, _ in if let i = s.companyIndex(id) { s.companies[i].status = .open } }
        return (e, id)
    }

    private func personName(_ e: GameEngine, _ owner: OwnerRef) -> String {
        ComputerLandlords.displayName(owner, countries: e.data.countries)
    }

    func testNoMarketListingShowsAMadeUpPersonForAComputerSeller() throws {
        let e = try MarketTestSupport.engine()
        let kinds: [ListingKind] = [.goods, .equipmentOrVehicle, .buildingForSale, .buildingForRent, .plot, .wholeBusiness]
        var checked = 0
        for kind in kinds {
            for row in e.marketListings(kind: kind) {
                guard let listing = e.state.marketWorld.market.listing(row.id), ComputerLandlords.isComputerPlayer(listing.seller) else { continue }
                checked += 1
                XCTAssertNotEqual(row.sellerName, personName(e, listing.seller))
                if kind == .goods && ComputerLandlords.isWholesaler(listing.seller) {
                    XCTAssertEqual(row.sellerName, ComputerLandlords.wholesalerName(listing.seller, countries: e.data.countries))
                    XCTAssertEqual(row.sellerKind, .player)
                } else {
                    XCTAssertTrue(governmentNames.union([ComputerLandlords.helpDeskName]).contains(row.sellerName), row.sellerName)
                    XCTAssertEqual(row.sellerKind, .government)
                }
            }
        }
        XCTAssertGreaterThan(checked, 0)
    }

    func testGoodsAndMachinesAreGovernmentImportsAndLandIsGovernment() throws {
        let e = try MarketTestSupport.engine()
        for row in e.marketListings(kind: .goods) + e.marketListings(kind: .equipmentOrVehicle) where row.sellerKind == .government {
            XCTAssertEqual(row.sellerName, row.good.map(ServiceHelp.isService) == true ? "Government help desk" : "Government imports")
        }
        for row in e.marketListings(kind: .buildingForRent) + e.marketListings(kind: .buildingForSale) + e.marketListings(kind: .plot) where row.sellerKind == .government {
            XCTAssertEqual(row.sellerName, "Government")
        }
    }

    func testTheFillerSellerIsGovernmentImports() throws {
        let e = try MarketTestSupport.engine()
        XCTAssertEqual(e.state.marketSellerName(MarketFiller.owner, role: .imports, catalog: MarketCatalog(state: e.state, data: e.data)), "Government imports")
        XCTAssertEqual(e.state.sellerKind(MarketFiller.owner), .government)
    }

    func testSupplierOffersPremisesAndVenturesNameTheGovernment() throws {
        let (e, id) = try supplierGame()
        var offersSeen = 0
        for row in e.supplierGoods(companyID: id) {
            for offer in e.supplierOffers(companyID: id, good: row.good) where offer.sellerKind == .government {
                offersSeen += 1
                XCTAssertEqual(offer.sellerName, offer.isService ? "Government help desk" : "Government imports")
                XCTAssertNotEqual(offer.sellerName, personName(e, .player(offer.sellerID)))
            }
        }
        XCTAssertGreaterThan(offersSeen, 0)
        let listings = e.premisesListings(companyID: id)
        XCTAssertFalse(listings.isEmpty)
        for l in listings {
            for owner in ComputerLandlords.owners(countryCode: "UK", seed: e.state.seed) { XCTAssertNotEqual(l.landlord, personName(e, owner)) }
            XCTAssertEqual(l.landlord, "Government")
        }
        let owner = OwnerRef.player("cp-UK-1")
        XCTAssertNotEqual(e.ventureOwnerName(owner), personName(e, owner))
        XCTAssertEqual(e.ventureOwnerName(owner), "State fund")
    }

    func testLeaseRowsNameTheGovernmentAsLandlord() throws {
        var e = try MarketTestSupport.engine(country: "UK", seed: 7)
        let offer = try XCTUnwrap(e.state.marketWorld.market.listings.first { $0.kind == .buildingForRent && $0.countryCode == "UK" })
        XCTAssertFalse(e.rentFromMarket(listingID: offer.id).isRefused)
        let lease = try XCTUnwrap(e.marketLeases().first)
        XCTAssertNotEqual(lease.counterpartName, personName(e, offer.seller))
        XCTAssertEqual(lease.counterpartName, "Government")
        XCTAssertEqual(lease.counterpartKind, .government)
    }

    func testRealPlayersComeFirstAndEachGroupKeepsPriceOrder() throws {
        var e = try MarketTestSupport.engine()
        let cement = MarketTestSupport.cement
        e.giveStock(cement, 10)
        let band = try XCTUnwrap(e.marketReference(good: cement, countryCode: "NO"))
        XCTAssertFalse(e.listGoodsForSale(good: cement, quantity: 10, unitPrice: (band.highestPrice * 0.99 * 100).rounded(.down) / 100).isRefused)
        let rows = e.marketListings(kind: .goods, countryCode: "NO")
        XCTAssertEqual(rows.first?.sellerKind, .you)
        XCTAssertEqual(rows.first?.isMine, true)
        let firstGovernment = try XCTUnwrap(rows.firstIndex { $0.sellerKind == .government })
        XCTAssertTrue(rows[firstGovernment...].allSatisfy { $0.sellerKind == .government })
        let government = Array(rows[firstGovernment...])
        XCTAssertEqual(government.map { [$0.unitPrice, Double($0.id)] }, government.sorted { ($0.unitPrice, $0.id) < ($1.unitPrice, $1.id) }.map { [$0.unitPrice, Double($0.id)] })
    }

    func testSupplierOffersPutGovernmentLast() throws {
        let (e, id) = try supplierGame()
        for row in e.supplierGoods(companyID: id) {
            let kinds = e.supplierOffers(companyID: id, good: row.good).map(\.sellerKind)
            if let first = kinds.firstIndex(of: .government) {
                XCTAssertTrue(kinds[first...].allSatisfy { $0 == .government })
            }
        }
    }

    func testAStoredContractFromAComputerSellerReadsAsGovernmentImports() throws {
        let contract = SupplierContract(id: 1, companyID: 1, good: GoodID(rawValue: "flour"), source: .seller("cp-NO-1"), sellerName: "Kari Nord", unitPrice: 1, unitsPerWeek: 5, startWeek: 0, endWeek: 9)
        let read = SupplierContract(contract.json)
        XCTAssertNotEqual(read.sellerName, "Kari Nord")
        XCTAssertEqual(read.sellerName, ComputerLandlords.wholesalerName(.player("cp-NO-1"), countries: try CountryBook.bundled()))
        let player = SupplierContract(id: 2, companyID: 1, good: GoodID(rawValue: "flour"), source: .seller("co:7"), sellerName: "Baker Ltd", unitPrice: 1, unitsPerWeek: 5, startWeek: 0, endWeek: 9)
        XCTAssertEqual(SupplierContract(player.json).sellerName, "Baker Ltd")
        let own = SupplierContract(id: 3, companyID: 1, good: GoodID(rawValue: "flour"), source: .ownProduction, sellerName: "Your own production", unitPrice: 0, unitsPerWeek: 5, startWeek: 0, endWeek: 9)
        XCTAssertEqual(SupplierContract(own.json).sellerName, "Your own production")
    }

    func testSellerKindIsSetFromTheOwner() throws {
        let e = try MarketTestSupport.engine()
        XCTAssertEqual(e.state.sellerKind(e.state.playerOwner), .you)
        XCTAssertEqual(e.state.sellerKind(.player("cp-NO-1")), .government)
        XCTAssertEqual(e.state.sellerKind(.player("someone-real")), .player)
    }
}
