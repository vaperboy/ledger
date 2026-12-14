import XCTest
import GameCore
import Finance
import Businesses
import PlayerMarket
@testable import Simulation

final class PlayerMarketAssetTests: XCTestCase {
    private func engineWithCafe() throws -> (GameEngine, Int) {
        var e = try MarketTestSupport.engine(country: "UK", seed: 7)
        guard case .success(let id) = e.startCompany(tradeID: "cafe", cityID: e.state.player.cityID) else { throw SetupFailure("no cafe") }
        e.update { s, d, _ in _ = CompanySetup.quickSetupReport(&s, companyID: id, data: d, options: CompanySetup.SetupOptions(optionalEquipment: true)) }
        return (e, id)
    }

    private func buy(_ e: inout GameEngine, listingID: Int, buyer: String) {
        e.update { s, d, _ in
            var world = s.marketWorld
            let catalog = MarketCatalog(state: s, data: d)
            let result = s.marketBuy(listingID: listingID, buyer: .player(buyer), quantity: nil, buyerCountryCode: "UK", world: &world, catalog: catalog)
            XCTAssertTrue(result.isSuccess, "\(result)")
            s.marketWorld = world
        }
    }

    func testEveryMachineIsItsOwnRecordWithItsOwnAgeAndANormalID() throws {
        let (e, id) = try engineWithCafe()
        let records = e.state.equipmentRecords(of: id)
        let machines = e.state.holdings.used(by: id, kind: .equipment).filter { $0.detail["line"]?.string != "fit" }
        let counted = records.object.filter { $0.key != "fit" && $0.value["sub"].isNull && $0.value["soft"].isNull }.reduce(0) { $0 + Int($1.value["n"].double) }
        XCTAssertEqual(machines.count, counted)
        XCTAssertGreaterThan(machines.count, 1)
        XCTAssertEqual(Set(machines.map(\.ref.id)).count, machines.count)
        XCTAssertTrue(machines.allSatisfy { $0.detail["yr"]?.int ?? 0 > 0 && $0.ref.id < e.state.nextID + 1 })
    }

    func testSellingAMachineToAnotherPlayerMovesTheRecordAndPaysMinusTheFee() throws {
        var (e, id) = try engineWithCafe()
        let machine = try XCTUnwrap(e.state.holdings.used(by: id, kind: .equipment).first { $0.detail["line"]?.string != "fit" && $0.detail["u"] != nil })
        let line = try XCTUnwrap(machine.detail["line"]?.string)
        let countBefore = Int(e.state.equipmentRecords(of: id)[line]["n"].double)
        let key = ModelKey.equipment(trade: "cafe", equipmentID: line)
        let band = try XCTUnwrap(e.marketReference(machineModel: key, ageYears: e.state.marketAgeYears(machine.ref), countryCode: "UK"))
        XCTAssertTrue(e.listMachineForSale(asset: machine.ref, unitPrice: band.referencePrice).isRefused, "in use")
        XCTAssertFalse(e.detachFromBusiness(machine.ref).isRefused)
        XCTAssertTrue(e.listMachineForSale(asset: machine.ref, unitPrice: band.highestPrice * 1.2).isRefused)
        let listing = try XCTUnwrap(e.listMachineForSale(asset: machine.ref, unitPrice: band.referencePrice).listingID)
        XCTAssertTrue(e.listMachineForSale(asset: machine.ref, unitPrice: band.referencePrice).isRefused, "already for sale")
        let cash = e.state.cash
        buy(&e, listingID: listing, buyer: "cp-UK-1")
        XCTAssertEqual(e.state.holdings.record(machine.ref)?.owner, .player("cp-UK-1"))
        XCTAssertNil(e.state.holdings.record(machine.ref)?.usedBy)
        XCTAssertEqual(e.state.cash, cash + band.referencePrice - SaleFee.onSale(of: band.referencePrice), accuracy: 0.01)
        let after = e.state.equipmentRecords(of: id)[line]
        XCTAssertEqual(Int(after["n"].double), countBefore - 1)
    }

    func testBuyingAComputerPlayersMachineKeepsItsAgeAndArrivesLater() throws {
        var e = try MarketTestSupport.engine(country: "UK", seed: 7)
        let offer = try XCTUnwrap(e.state.marketWorld.market.listings.first { $0.kind == .equipmentOrVehicle && $0.countryCode == "UK" })
        let ref = try XCTUnwrap(offer.assets.first)
        let year = try XCTUnwrap(e.state.holdings.record(ref)?.detail["yr"]?.int)
        XCTAssertFalse(e.buyFromMarket(listingID: offer.id).isRefused)
        let record = try XCTUnwrap(e.state.holdings.record(ref))
        XCTAssertEqual(record.owner, e.state.playerOwner)
        XCTAssertEqual(record.detail["yr"]?.int, year)
        XCTAssertNotNil(record.detail["arr"])
        e.nextDay()
        XCTAssertNil(e.state.holdings.record(ref)?.detail["arr"])
    }

    func testRentingABuildingStartsALeaseAndPaysTheFirstMonth() throws {
        var e = try MarketTestSupport.engine(country: "UK", seed: 7)
        let offer = try XCTUnwrap(e.state.marketWorld.market.listings.first { $0.kind == .buildingForRent && $0.countryCode == "UK" })
        let landlordCash = e.state.marketWorld.computerCash[offer.seller.computerID] ?? 0
        let cash = e.state.cash
        XCTAssertFalse(e.rentFromMarket(listingID: offer.id).isRefused)
        let lease = try XCTUnwrap(e.state.leases.first { $0.building == offer.assets[0] })
        XCTAssertEqual(lease.tenant, e.state.playerOwner)
        XCTAssertEqual(lease.landlord, offer.seller)
        XCTAssertEqual(lease.termMonths, offer.leaseTermMonths)
        XCTAssertEqual(e.state.cash, cash - offer.unitPrice, accuracy: 0.01)
        XCTAssertEqual(e.state.marketWorld.computerCash[offer.seller.computerID] ?? 0, landlordCash + offer.unitPrice, accuracy: 0.01, "no fee on rent")
        XCTAssertNil(e.state.marketWorld.market.listing(offer.id))
        XCTAssertEqual(e.state.holdings.record(offer.assets[0])?.owner, offer.seller)
    }

    func testListingABuildingForRentAndForSaleNeedsAnIdleBuildingOfYours() throws {
        var e = try MarketTestSupport.engine(country: "UK", seed: 7)
        var building = AssetRef(kind: .building, id: 0)
        e.update { s, _, _ in building = s.addHolding(.building, owner: s.playerOwner, detail: ["pk": "shop", "m2": 40, "value": 2_000_000, "cc": "UK", "ltitle": "My shop"]) }
        XCTAssertTrue(e.listBuildingForSale(building: building, price: 9_000_000).isRefused)
        let rentId = try XCTUnwrap(e.listBuildingForRent(building: building, monthlyRent: 11_000, termMonths: 12).listingID)
        XCTAssertTrue(e.listBuildingForSale(building: building, price: 2_000_000).isRefused, "already listed")
        XCTAssertFalse(e.withdrawMarketListing(rentId).isRefused)
        let saleId = try XCTUnwrap(e.listBuildingForSale(building: building, price: 2_100_000).listingID)
        let cash = e.state.cash
        buy(&e, listingID: saleId, buyer: "cp-UK-2")
        XCTAssertEqual(e.state.holdings.record(building)?.owner, .player("cp-UK-2"))
        XCTAssertEqual(e.state.cash, cash + 2_100_000 - SaleFee.onSale(of: 2_100_000), accuracy: 0.01)
        XCTAssertEqual(e.state.marketWorld.itemSales.count, 1)
        XCTAssertTrue(e.state.marketWorld.market.trades.allSatisfy { $0.subject != .kind(.buildingForSale) })
    }

    func testListingAPlot() throws {
        var e = try MarketTestSupport.engine(country: "UK", seed: 7)
        var plot = AssetRef(kind: .plot, id: 0)
        e.update { s, _, _ in plot = s.addHolding(.plot, owner: s.playerOwner, detail: ["value": 500_000, "cc": "UK"]) }
        let id = try XCTUnwrap(e.listPlotForSale(plot: plot, price: 520_000).listingID)
        buy(&e, listingID: id, buyer: "cp-UK-1")
        XCTAssertEqual(e.state.holdings.record(plot)?.owner, .player("cp-UK-1"))
    }

    func testAWholeBusinessSaleMovesItsBuildingsMachinesStaffAndLeaseAndLoansStay() throws {
        var (e, id) = try engineWithCafe()
        var contract = AssetRef(kind: .employmentContract, id: 0)
        e.update { s, _, _ in
            contract = AssetRef(kind: .employmentContract, id: 999_001)
            var member = StaffMember(raw: ["name": "Baker"]); member.id = 999_001; member.role = "baker"; member.monthlyWage = 3000
            s.hireStaff(member, intoBusiness: id)
            var loan = Loan(raw: [:]); loan.id = s.makeID(); loan.kind = "cons"; loan.name = "Loan"; loan.balance = 5000; loan.originalAmount = 5000
            s.loans.append(loan)
        }
        let loansBefore = e.state.loans.count
        let bundle = e.state.businessBundle(id)
        XCTAssertFalse(bundle.equipment.isEmpty)
        XCTAssertTrue(bundle.staffContracts.contains(contract))
        let leased = try XCTUnwrap(e.state.holdings.used(by: id, kind: .building).first)
        let hadLease = e.state.lease(on: leased.ref) != nil
        let catalog = MarketCatalog(state: e.state, data: e.data)
        let price = e.state.marketBusinessValue(bundle, catalog: catalog, countryCode: "UK")
        XCTAssertTrue(e.listBusinessForSale(companyID: id, price: price * 3).isRefused)
        let listing = try XCTUnwrap(e.listBusinessForSale(companyID: id, price: price).listingID)
        let cash = e.state.cash
        buy(&e, listingID: listing, buyer: "cp-UK-1")
        let buyer = OwnerRef.player("cp-UK-1")
        XCTAssertEqual(e.state.company(id)?.status, .sold)
        XCTAssertEqual(e.state.cash, cash + price - SaleFee.onSale(of: price), accuracy: 0.01)
        for ref in bundle.equipment + bundle.staffContracts + bundle.buildings { XCTAssertEqual(e.state.holdings.record(ref)?.owner, buyer, "\(ref)") }
        XCTAssertTrue(e.state.holdings.used(by: id).isEmpty)
        XCTAssertEqual(e.state.loans.count, loansBefore, "loans stay with the seller")
        if hadLease { XCTAssertEqual(e.state.lease(on: leased.ref)?.tenant, buyer) }
        XCTAssertEqual(e.state.people[999_001]?.employerID ?? 0, 0)
    }
}
