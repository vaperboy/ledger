import XCTest
import GameCore
import PlayerMarket
@testable import Businesses
@testable import Simulation

final class PlayerMarketAttachTests: XCTestCase {
    private func engineWithCafe() throws -> (GameEngine, Int) {
        var e = try MarketTestSupport.engine(country: "UK", seed: 7)
        guard case .success(let id) = e.startCompany(tradeID: "cafe", cityID: e.state.player.cityID) else { throw SetupFailure("no cafe") }
        e.update { s, d, _ in _ = CompanySetup.quickSetupReport(&s, companyID: id, data: d, options: CompanySetup.SetupOptions(optionalEquipment: true)) }
        return (e, id)
    }

    private func espressoMachine(_ e: GameEngine, _ id: Int) throws -> HoldingRecord {
        try XCTUnwrap(e.state.machines(ofBusiness: id, line: "esp").first)
    }

    func testDetachingAMachineIdlesItAndAttachingPutsItBack() throws {
        var (e, id) = try engineWithCafe()
        let machine = try espressoMachine(e, id)
        let count = e.state.equipmentRecords(of: id)["esp"]["n"].int
        let book = e.state.equipmentRecords(of: id)["esp"]["bv"].double
        e.update { s, _, _ in s.setBuildingDetail(machine.ref, MarketHoldingDetail.model, .string("eq.cafe.esp")) }
        XCTAssertFalse(e.detachFromBusiness(machine.ref).isRefused)
        XCTAssertNil(e.state.holdings.record(machine.ref)?.usedBy)
        XCTAssertEqual(e.state.equipmentRecords(of: id)["esp"]["n"].int, count - 1)
        XCTAssertTrue(e.detachFromBusiness(machine.ref).isRefused)
        XCTAssertFalse(e.attachToBusiness(machine.ref, companyID: id).isRefused)
        XCTAssertEqual(e.state.holdings.record(machine.ref)?.usedBy, id)
        XCTAssertEqual(e.state.equipmentRecords(of: id)["esp"]["n"].int, count)
        XCTAssertEqual(e.state.equipmentRecords(of: id)["esp"]["bv"].double, book, accuracy: 0.01)
    }

    func testAMachineOfAnotherTradeOrAnotherOwnerCannotBeAttached() throws {
        var (e, id) = try engineWithCafe()
        let machine = try espressoMachine(e, id)
        e.update { s, _, _ in
            s.setBuildingDetail(machine.ref, MarketHoldingDetail.model, .string("eq.barber.chair"))
            try? s.holdings.unassign(machine.ref)
        }
        XCTAssertTrue(e.attachToBusiness(machine.ref, companyID: id).isRefused)
        e.update { s, _, _ in
            s.setBuildingDetail(machine.ref, MarketHoldingDetail.model, .string("eq.cafe.esp"))
            try? s.holdings.transfer(machine.ref, to: .player("cp-UK-1"))
        }
        XCTAssertTrue(e.attachToBusiness(machine.ref, companyID: id).isRefused)
    }

    func testABoughtVehicleCanBeAttachedAfterItArrives() throws {
        var (e, id) = try engineWithCafe()
        let offer = try XCTUnwrap(e.state.marketWorld.market.listings.first { $0.kind == .equipmentOrVehicle && $0.countryCode == "UK" && $0.assets.first?.kind == .vehicle })
        let ref = try XCTUnwrap(offer.assets.first)
        XCTAssertFalse(e.buyFromMarket(listingID: offer.id).isRefused)
        XCTAssertTrue(e.attachToBusiness(ref, companyID: id).isRefused, "still in transit")
        for _ in 0..<6 { e.nextDay() }
        XCTAssertFalse(e.attachToBusiness(ref, companyID: id).isRefused)
        XCTAssertEqual(e.state.holdings.record(ref)?.usedBy, id)
        XCTAssertTrue(e.attachToBusiness(ref, companyID: id).isRefused, "already in use")
        XCTAssertFalse(e.detachFromBusiness(ref).isRefused)
        XCTAssertNil(e.state.holdings.record(ref)?.usedBy)
    }

    func testABoughtMachineOfTheRightTradeJoinsTheBusinessLine() throws {
        var (e, id) = try engineWithCafe()
        let own = try espressoMachine(e, id)
        let count = e.state.equipmentRecords(of: id)["esp"]["n"].int
        e.update { s, _, _ in
            s.setBuildingDetail(own.ref, MarketHoldingDetail.model, .string("eq.cafe.esp"))
            try? s.holdings.transfer(own.ref, to: .player("cp-UK-1"))
            try? s.holdings.unassign(own.ref)
        }
        e.update { s, d, _ in
            var world = s.marketWorld
            let catalog = MarketCatalog(state: s, data: d)
            let listing = s.marketList(ListingRequest(seller: .player("cp-UK-1"), kind: .equipmentOrVehicle, countryCode: "UK", assets: [own.ref], unitPrice: 50_000), world: &world, catalog: catalog)
            XCTAssertTrue(listing.isSuccess, "\(listing)")
            s.marketWorld = world
        }
        let offer = try XCTUnwrap(e.state.marketWorld.market.listings.first { $0.assets.first == own.ref })
        XCTAssertFalse(e.buyFromMarket(listingID: offer.id).isRefused)
        for _ in 0..<6 { e.nextDay() }
        XCTAssertEqual(e.state.equipmentRecords(of: id)["esp"]["n"].int, count - 1)
        XCTAssertFalse(e.attachToBusiness(own.ref, companyID: id).isRefused)
        XCTAssertEqual(e.state.equipmentRecords(of: id)["esp"]["n"].int, count)
        XCTAssertNotNil(e.state.equipmentUnits(of: id)["esp"].array.first)
    }
}
