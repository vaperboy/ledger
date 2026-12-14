import XCTest
import GameCore
import Countries
import Finance
@testable import Businesses
@testable import Simulation

final class ManagerLocationStaffingTests: XCTestCase {
    private func chain(manager: Bool, extraStaff: Int = 3) throws -> (GameEngine, Int) {
        var e = try ScenarioTests.engine()
        let id = ScenarioTests.start(&e, "cafe")
        e.update { s, _, _ in PlayerLevel.award(&s, PlayerLevel.threshold(LevelGates.level(.chain))) }
        for _ in 0..<extraStaff { ScenarioTests.hire(&e, id, role: "barista") }
        var opened = 0
        for city in e.homeCountry.cities.map({ $0.id }) where opened < 2 {
            guard let listing = e.locationListings(companyID: id, cityID: city).first else { continue }
            if e.openLocation(companyID: id, cityID: city, listing: listing) == .ok { opened += 1 }
        }
        XCTAssertEqual(opened, 2)
        if manager {
            e.update { s, data, _ in
                guard let co = s.company(id), let bd = data.catalog[co.type] else { return }
                for _ in 0..<4 {
                    let c = ManagerModel.generateCandidate(company: s.company(id), type: bd.managerType, state: &s, data: data)
                    if ManagerModel.hire(&s, personID: c.id, companyID: id, monthlyWage: c.askingMonthlyWage * 1.4, data: data) == .ok { break }
                }
            }
            XCTAssertNotNil(e.state.company(id)?.managerID)
        }
        return (e, id)
    }

    private func counts(_ e: GameEngine, _ id: Int) -> [Int] {
        e.locationLines(companyID: id).map(\.staffCount)
    }

    private func weekly(_ e: inout GameEngine) {
        e.update { s, d, _ in ManagerModel.weekly(&s, data: d) }
    }

    func testManagerSpreadsUnplacedStaffOverEveryLocation() throws {
        var (e, id) = try chain(manager: true)
        XCTAssertEqual(e.locationLines(companyID: id).count, 3)
        XCTAssertEqual(counts(e, id), [0, 0, 0])
        weekly(&e)
        let after = counts(e, id)
        let total = e.state.staff(ofBusiness: id).count
        XCTAssertGreaterThanOrEqual(total, 3)
        XCTAssertEqual(after.reduce(0, +), total)
        XCTAssertTrue(after.allSatisfy { $0 >= 1 }, "\(after)")
    }

    func testManagerHireGoesToTheLocationWithTheBiggestGap() throws {
        var (e, id) = try chain(manager: true)
        let lines = e.locationLines(companyID: id)
        for m in e.state.staff(ofBusiness: id) { e.assignStaff(companyID: id, personID: m.id, to: lines[0].building) }
        var hired = 0
        e.update { s, data, _ in
            let cands = (0..<3).map { _ in Hiring.generateCandidate(role: "barista", company: s.company(id), tier: "mid", faces: false, state: &s, data: data) }
            for p in cands { s.people[p.id] = p }
            hired = AutoHire.hireWorker(role: "barista", companyID: id, candidates: cands, state: &s, data: data)?.id ?? 0
        }
        XCTAssertNotEqual(hired, 0)
        let placed = try XCTUnwrap(e.state.staff(ofBusiness: id).first { $0.id == hired }?.locationBuildingID)
        XCTAssertNotEqual(placed, lines[0].building.id)
        let after = counts(e, id)
        XCTAssertEqual(after[0], e.state.staff(ofBusiness: id).count - 1)
        XCTAssertEqual(after[1] + after[2], 1)
    }

    func testPersonPlacedByTheOwnerStaysPut() throws {
        var (e, id) = try chain(manager: true)
        let lines = e.locationLines(companyID: id)
        let staff = e.state.staff(ofBusiness: id)
        for m in staff { e.assignStaff(companyID: id, personID: m.id, to: lines[2].building) }
        weekly(&e)
        weekly(&e)
        XCTAssertEqual(counts(e, id), [0, 0, staff.count])
    }

    func testWithoutAManagerNothingIsMoved() throws {
        var (e, id) = try chain(manager: false)
        weekly(&e)
        XCTAssertEqual(counts(e, id), [0, 0, 0])
        let lines = e.locationLines(companyID: id)
        let first = try XCTUnwrap(e.state.staff(ofBusiness: id).first)
        e.assignStaff(companyID: id, personID: first.id, to: lines[1].building)
        weekly(&e)
        XCTAssertEqual(counts(e, id), [0, 1, 0])
    }

    func testOwnerPlacementSurvivesSaveAndLoad() throws {
        var (e, id) = try chain(manager: true)
        let lines = e.locationLines(companyID: id)
        let staff = e.state.staff(ofBusiness: id)
        for m in staff { e.assignStaff(companyID: id, personID: m.id, to: lines[1].building) }
        let data = try JSONEncoder().encode(e.state)
        var loaded = try JSONDecoder().decode(GameState.self, from: data)
        XCTAssertEqual(loaded.staff(ofBusiness: id, atBuilding: lines[1].building).count, staff.count)
        ManagerModel.weekly(&loaded, data: e.data)
        XCTAssertEqual(loaded.staff(ofBusiness: id, atBuilding: lines[1].building).count, staff.count)
    }

    func testSaveWithoutTheMarkerLoadsAndTheManagerMayMoveThem() throws {
        var (e, id) = try chain(manager: true)
        let lines = e.locationLines(companyID: id)
        let staff = e.state.staff(ofBusiness: id)
        e.update { s, _, _ in
            for m in staff {
                guard var r = s.holdings.record(AssetRef(kind: .employmentContract, id: m.id)) else { continue }
                r.detail["loc"] = .number(Double(lines[1].building.id))
                r.detail["own"] = nil
                try? s.holdings.setDetail(r.ref, r.detail)
            }
        }
        let data = try JSONEncoder().encode(e.state)
        var loaded = try JSONDecoder().decode(GameState.self, from: data)
        XCTAssertEqual(loaded.staff(ofBusiness: id, atBuilding: lines[1].building).count, staff.count)
        ManagerModel.weekly(&loaded, data: e.data)
        XCTAssertLessThan(loaded.staff(ofBusiness: id, atBuilding: lines[1].building).count, staff.count)
    }
}
