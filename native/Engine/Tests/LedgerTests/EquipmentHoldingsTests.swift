import XCTest
import GameCore
import Finance
@testable import Businesses
import Simulation

final class EquipmentHoldingsTests: XCTestCase {
    private func engineWithCafe(seed: Int = 7) throws -> (GameEngine, Int) {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "T", seed: seed)
        e.update { s, _, _ in Ledger.move(&s, 60_000_000, why: "Test funds") }
        guard case .success(let id) = e.startCompany(tradeID: "cafe", cityID: e.state.player.cityID) else { throw SetupFailure("no cafe") }
        e.update { s, d, _ in _ = CompanySetup.quickSetupReport(&s, companyID: id, data: d, options: CompanySetup.SetupOptions(optionalEquipment: true)) }
        return (e, id)
    }

    private func machine(_ e: GameEngine, _ id: Int) throws -> (line: String, units: Int) {
        let records = e.state.equipmentRecords(of: id)
        let line = try XCTUnwrap(records.object.keys.sorted().first { $0 != "fit" && records[$0]["sub"].isNull && records[$0]["soft"].isNull && records[$0]["n"].double >= 1 })
        return (line, Int(records[line]["n"].double))
    }

    func testEquipmentIsHeldByThePlayerAndUsedByTheBusiness() throws {
        let (e, id) = try engineWithCafe()
        let lines = e.state.holdings.used(by: id, kind: .equipment)
        XCTAssertFalse(lines.isEmpty)
        for line in lines {
            XCTAssertEqual(line.owner, e.state.playerOwner)
            XCTAssertEqual(line.usedBy, id)
        }
        let company = try XCTUnwrap(e.state.company(id))
        for key in ["eq", "units", "lease", "veh", "stk", "eqL"] { XCTAssertNil(company.raw[key], key) }
    }

    func testCapacityReadsWhatTheBusinessUsesFromHoldings() throws {
        var (e, id) = try engineWithCafe()
        let (line, units) = try machine(e, id)
        let bd = try XCTUnwrap(e.data.catalog["cafe"])
        let spec = try XCTUnwrap(bd.equipment.first { $0.id == line })
        let co = try XCTUnwrap(e.state.company(id))
        XCTAssertEqual(CapacityModel.equipmentCount(e.state, co, spec), Double(units))
        e.update { s, _, _ in
            for record in s.holdings.used(by: id, kind: .equipment) where record.detail["line"]?.string == line { try? s.holdings.unassign(record.ref) }
        }
        XCTAssertEqual(CapacityModel.equipmentCount(e.state, co, spec), 0, "an idle unit is not used by the business")
        XCTAssertTrue(e.state.holdings.idle(of: e.state.playerOwner, kind: .equipment).contains { $0.detail["line"]?.string == line }, "an idle unit stays owned")
    }

    func testAnIdleUnitCanBeAssignedToAnotherBusiness() throws {
        var (e, id) = try engineWithCafe()
        let (line, units) = try machine(e, id)
        var other = 0
        e.update { s, _, ctx in
            _ = ctx
            let refs = s.holdings.used(by: id, kind: .equipment).filter { $0.detail["line"]?.string == line }.map(\.ref)
            other = s.makeID()
            for ref in refs {
                try? s.holdings.unassign(ref)
                try? s.holdings.assign(ref, toBusiness: other)
            }
        }
        XCTAssertEqual(e.state.equipmentRecords(of: other)[line]["n"].double, Double(units))
        XCTAssertTrue(e.state.equipmentRecords(of: id)[line].isNull)
    }

    func testSellingAUnitRemovesItFromHoldingsAndTheLastUnitRemovesTheLine() throws {
        var (e, id) = try engineWithCafe()
        let (line, units) = try machine(e, id)
        var remaining = units
        while remaining > 0 {
            let unit = try XCTUnwrap(e.state.equipmentUnits(of: id)[line].array.first)["u"].int
            XCTAssertGreaterThan(e.sellEquipmentUnit(companyID: id, equipmentID: line, unitID: unit), 0)
            remaining -= 1
            XCTAssertEqual(e.state.equipmentUnits(of: id)[line].array.count, remaining)
            XCTAssertEqual(e.state.holdings.used(by: id, kind: .equipment).contains { $0.detail["line"]?.string == line }, remaining > 0)
        }
        XCTAssertTrue(e.state.equipmentRecords(of: id)[line].isNull)
    }

    func testBuyingAndSellingAVehicleMovesItInAndOutOfHoldings() throws {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "T", seed: 9)
        e.update { s, _, _ in Ledger.move(&s, 80_000_000, why: "Test funds") }
        guard case .success(let id) = e.startCompany(tradeID: "taxi", cityID: e.state.player.cityID) else { throw SetupFailure("no taxi") }
        let car = try XCTUnwrap(e.equipmentNeeds(companyID: id).first { $0.isVehicle })
        let makes = e.vehicleOffers(companyID: id, equipmentID: car.equipmentID)
        let before = e.state.holdings.used(by: id, kind: .vehicle).count
        XCTAssertEqual(e.buyVehicleItem(companyID: id, equipmentID: car.equipmentID, offer: makes[0], payment: .cash), .ok)
        let held = e.state.holdings.used(by: id, kind: .vehicle)
        XCTAssertEqual(held.count, before + 1)
        XCTAssertTrue(held.allSatisfy { $0.owner == e.state.playerOwner })
        XCTAssertNil(e.state.company(id)?.raw["veh"])
        let vehicleID = try XCTUnwrap(e.state.vehicles(of: id).last)["id"].int
        XCTAssertNotNil(e.state.holdings.record(AssetRef(kind: .vehicle, id: vehicleID)))
        XCTAssertGreaterThan(e.sellVehicle(companyID: id, vehicleID: vehicleID), 0)
        XCTAssertNil(e.state.holdings.record(AssetRef(kind: .vehicle, id: vehicleID)))
        XCTAssertEqual(e.state.holdings.used(by: id, kind: .vehicle).count, before)
    }

    func testLeasedEquipmentAndLeaseCostsAreHeldAndEndedThroughHoldings() throws {
        var (e, id) = try engineWithCafe()
        e.update { s, _, _ in
            s.setLeasedEquipment(.object(["oven": .number(2)]), for: id)
            s.setEquipmentLeaseMonthly(.object(["oven": .number(433)]), for: id)
        }
        XCTAssertEqual(e.state.leasedEquipment(of: id)["oven"].double, 2)
        XCTAssertEqual(e.state.equipmentLeaseMonthly(of: id)["oven"].double, 433)
        e.update { s, _, _ in XCTAssertTrue(EquipmentMarket.endLease(&s, companyID: id, equipmentID: "oven")) }
        XCTAssertTrue(e.state.leasedEquipment(of: id).object.isEmpty)
        XCTAssertTrue(e.state.equipmentLeaseMonthly(of: id).object.isEmpty)
    }

    func testDealerStockIsHeldAsVehiclesAndSeparateFromTheFleet() throws {
        var (e, id) = try engineWithCafe()
        e.update { s, _, _ in
            s.setVehicleStock([.object(["id": 5, "name": "Hatchback", "fair": 4000, "cost": 3500])], for: id)
            s.setVehicles([.object(["id": 6, "eq": "van", "bv": 1000])], for: id)
        }
        XCTAssertEqual(e.state.vehicleStock(of: id).count, 1)
        XCTAssertEqual(e.state.vehicleStock(of: id)[0]["name"].string, "Hatchback")
        XCTAssertEqual(e.state.vehicles(of: id).count, 1)
        XCTAssertEqual(e.state.holdings.used(by: id, kind: .vehicle).count, 2)
        e.update { s, _, _ in s.setVehicleStock([], for: id) }
        XCTAssertTrue(e.state.vehicleStock(of: id).isEmpty)
        XCTAssertEqual(e.state.vehicles(of: id).count, 1)
    }

    func testClosingTheBusinessForGoodReleasesItsEquipmentAndVehicles() throws {
        var (e, id) = try engineWithCafe()
        e.update { s, _, _ in s.setVehicles([.object(["id": 6, "eq": "van", "bv": 1000])], for: id) }
        XCTAssertFalse(e.state.holdings.used(by: id).filter { $0.ref.kind == .equipment || $0.ref.kind == .vehicle }.isEmpty)
        e.update { s, _, _ in s.releaseEquipmentAndVehicles(of: id) }
        XCTAssertTrue(e.state.holdings.used(by: id).filter { $0.ref.kind == .equipment || $0.ref.kind == .vehicle }.isEmpty)
    }

    func testEquipmentAndVehiclesSurviveSavingAndLoading() throws {
        var (e, id) = try engineWithCafe()
        e.update { s, _, _ in s.setVehicles([.object(["id": 6, "eq": "van", "bv": 1000, "cond": 0.9])], for: id) }
        let records = e.state.equipmentRecords(of: id)
        let units = e.state.equipmentUnits(of: id)
        let loaded = try JSONDecoder().decode(GameState.self, from: JSONEncoder().encode(e.state))
        XCTAssertEqual(loaded.equipmentRecords(of: id), records)
        XCTAssertEqual(loaded.equipmentUnits(of: id), units)
        XCTAssertEqual(loaded.vehicles(of: id).count, 1)
        XCTAssertEqual(loaded.vehicles(of: id)[0]["cond"].double, 0.9)
    }
}
