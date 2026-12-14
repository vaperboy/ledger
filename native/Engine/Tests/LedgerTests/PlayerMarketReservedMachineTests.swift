import XCTest
import GameCore
import Businesses
import PlayerMarket
@testable import Simulation

final class PlayerMarketReservedMachineTests: XCTestCase {
    private func engineWithCafe() throws -> (GameEngine, Int) {
        var e = try MarketTestSupport.engine(country: "UK", seed: 7)
        guard case .success(let id) = e.startCompany(tradeID: "cafe", cityID: e.state.player.cityID) else { throw SetupFailure("no cafe") }
        e.update { s, d, _ in _ = CompanySetup.quickSetupReport(&s, companyID: id, data: d, options: CompanySetup.SetupOptions(optionalEquipment: true)) }
        return (e, id)
    }

    private func installedMachine(_ e: GameEngine, _ id: Int) throws -> HoldingRecord {
        try XCTUnwrap(e.state.holdings.used(by: id, kind: .equipment).first { $0.detail["line"]?.string != "fit" && $0.detail["u"] != nil })
    }

    private func price(_ e: GameEngine, _ ref: AssetRef) throws -> Double {
        let key = try XCTUnwrap(e.state.marketMachineKey(ref)).rawValue
        return try XCTUnwrap(e.marketReference(machineModel: key, ageYears: e.state.marketAgeYears(ref), countryCode: "UK")).referencePrice
    }

    private func legacyListing(_ e: inout GameEngine, _ ref: AssetRef) {
        e.update { s, d, _ in
            let catalog = MarketCatalog(state: s, data: d)
            var world = s.marketWorld
            let key = s.tagMachineModel(ref)
            let base = s.marketBasePrice(kind: .equipmentOrVehicle, good: key, assets: [ref], bundle: nil, countryCode: "UK", catalog: catalog) ?? 0
            let request = ListingRequest(seller: s.playerOwner, kind: .equipmentOrVehicle, countryCode: "UK", good: key, assets: [ref], unitPrice: base)
            XCTAssertTrue(ListingActions.add(to: &world.market, request: request, today: s.marketToday, basePrice: base).isSuccess)
            s.marketWorld = world
        }
    }

    func testRuleOffersOnlyUnlistedMachinesThatAreNotWorking() {
        XCTAssertTrue(MarketMachineRule.isOffered(state: .idle, isListed: false))
        XCTAssertTrue(MarketMachineRule.isOffered(state: .inTransit(daysLeft: 2), isListed: false))
        XCTAssertFalse(MarketMachineRule.isOffered(state: .working(companyID: 1, companyName: "A"), isListed: false))
        XCTAssertFalse(MarketMachineRule.isOffered(state: .idle, isListed: true))
    }

    func testMachineInUseIsNotOfferedAndCannotBeListed() throws {
        var (e, id) = try engineWithCafe()
        let machine = try installedMachine(e, id)
        XCTAssertFalse(e.marketOwnedMachines().contains { $0.ref == machine.ref })
        XCTAssertFalse(e.marketOwnedMachines().contains { if case .working = $0.state { return true } else { return false } })
        XCTAssertTrue(e.listMachineForSale(asset: machine.ref, unitPrice: try price(e, machine.ref)).isRefused)
        XCTAssertNil(e.state.marketWorld.market.listings.first { $0.assets.contains(machine.ref) })
    }

    func testListedSpareMachineIsReservedUntilTheListingIsWithdrawn() throws {
        var (e, id) = try engineWithCafe()
        let machine = try installedMachine(e, id)
        XCTAssertFalse(e.detachFromBusiness(machine.ref).isRefused)
        XCTAssertTrue(e.marketOwnedMachines().contains { $0.ref == machine.ref })
        let listing = try XCTUnwrap(e.listMachineForSale(asset: machine.ref, unitPrice: try price(e, machine.ref)).listingID)
        XCTAssertFalse(e.marketOwnedMachines().contains { $0.ref == machine.ref })
        XCTAssertTrue(e.listMachineForSale(asset: machine.ref, unitPrice: try price(e, machine.ref)).isRefused)
        XCTAssertTrue(e.attachToBusiness(machine.ref, companyID: id).isRefused)
        XCTAssertFalse(e.withdrawMarketListing(listing).isRefused)
        XCTAssertTrue(e.marketOwnedMachines().contains { $0.ref == machine.ref })
        XCTAssertFalse(e.attachToBusiness(machine.ref, companyID: id).isRefused)
    }

    func testListedMachineStillInUseLeavesTheCompanyEquipmentAndComesBackWhenTheListingGoes() throws {
        var (e, id) = try engineWithCafe()
        let machine = try installedMachine(e, id)
        let line = try XCTUnwrap(machine.detail["line"]?.string)
        let before = try XCTUnwrap(e.ownedEquipment(companyID: id).first { $0.equipmentID == line })
        legacyListing(&e, machine.ref)
        let during = e.ownedEquipment(companyID: id).first { $0.equipmentID == line }
        XCTAssertEqual(during?.count ?? 0, before.count - 1)
        XCTAssertEqual(during?.units.count ?? 0, before.units.count - 1)
        XCTAssertFalse(during?.units.contains { $0.id == machine.detail["u"]?.int } ?? false)
        XCTAssertTrue(e.listMachineForSale(asset: machine.ref, unitPrice: try price(e, machine.ref)).isRefused)
        XCTAssertFalse(e.withdrawMarketListing(try XCTUnwrap(e.state.marketWorld.market.listings.first { $0.assets.contains(machine.ref) }?.id)).isRefused)
        let after = try XCTUnwrap(e.ownedEquipment(companyID: id).first { $0.equipmentID == line })
        XCTAssertEqual(after.count, before.count)
        XCTAssertEqual(after.units.count, before.units.count)
    }
}

final class SpareEquipmentTests: XCTestCase {
    private func engineWithCafe() throws -> (GameEngine, Int) {
        var e = try MarketTestSupport.engine(country: "UK", seed: 7)
        guard case .success(let id) = e.startCompany(tradeID: "cafe", cityID: e.state.player.cityID) else { throw SetupFailure("no cafe") }
        e.update { s, d, _ in _ = CompanySetup.quickSetupReport(&s, companyID: id, data: d, options: CompanySetup.SetupOptions(optionalEquipment: true)) }
        return (e, id)
    }

    func testTakingAUnitOutOfUseMakesItSpareForThatCompanyAndOffersItForSale() throws {
        var (e, id) = try engineWithCafe()
        let machine = try XCTUnwrap(e.state.holdings.used(by: id, kind: .equipment).first { $0.detail["line"]?.string != "fit" && $0.detail["u"] != nil })
        let line = try XCTUnwrap(machine.detail["line"]?.string)
        let unit = try XCTUnwrap(machine.detail["u"]?.int)
        XCTAssertTrue(e.spareMachines(forCompany: id).isEmpty)
        let before = Int(e.state.equipmentRecords(of: id)[line]["n"].double)
        XCTAssertFalse(e.takeEquipmentUnitOutOfUse(companyID: id, equipmentID: line, unitID: unit).isRefused)
        XCTAssertEqual(Int(e.state.equipmentRecords(of: id)[line]["n"].double), before - 1)
        XCTAssertEqual(e.spareMachines(forCompany: id).map(\.ref), [machine.ref])
        XCTAssertTrue(e.takeEquipmentUnitOutOfUse(companyID: id, equipmentID: line, unitID: unit).isRefused)
        let band = try XCTUnwrap(e.spareMachines(forCompany: id).first?.band)
        XCTAssertFalse(e.listMachineForSale(asset: machine.ref, unitPrice: band.referencePrice).isRefused)
        XCTAssertTrue(e.spareMachines(forCompany: id).isEmpty)
    }
}
