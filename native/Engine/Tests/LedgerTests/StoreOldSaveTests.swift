import XCTest
import GameCore
import Countries
import Finance
import Businesses
import SaveSystem
import Simulation

final class StoreOldSaveTests: XCTestCase {
    private func played(_ name: String, days: Int) throws -> (cash: Double, revenue: Double) {
        let (store, dir) = try SaveVersionTests.store()
        defer { try? FileManager.default.removeItem(at: dir) }
        try SaveVersionTests.place(try SaveVersionTests.fixture(name), in: dir)
        let loaded = try store.load()
        var e = try ScenarioTests.engine()
        e.update { s, _, _ in s = loaded }
        ScenarioTests.play(&e, days: days)
        return (e.state.cash, e.state.companies.reduce(0) { $0 + $1.lastWeek.revenue })
    }

    func testOldSavesEarnWhatTheyEarnedBeforeStoresHadTheirOwnTeams() throws {
        let before = ["save_native_v23_cafe": (cash: 20_001_555_219.0, revenue: 305.0), "save_native_v22_cafe": (cash: 20_001_555_219.0, revenue: 305.0),
                      "save_native_v18_cafe": (cash: 20_001_536_020.0, revenue: 508.0), "save_native_v17_cafe": (cash: 20_001_536_019.0, revenue: 508.0)]
        for (name, was) in before {
            let now = try played(name, days: 28)
            XCTAssertEqual(now.cash, was.cash, accuracy: abs(was.cash - 20_000_000_000) * 0.02, name)
            XCTAssertEqual(now.revenue, was.revenue, accuracy: was.revenue * 0.02, name)
        }
    }

    func testStoresFromBeforeKeepSellingAsTheyDid() throws {
        var e = try ScenarioTests.engine()
        let id = ScenarioTests.start(&e, "cafe")
        e.update { s, _, _ in PlayerLevel.award(&s, PlayerLevel.threshold(17)) }
        ScenarioTests.hire(&e, id, role: "barista")
        ScenarioTests.hire(&e, id, role: "barista")
        e.update { s, _, _ in
            guard let i = s.companyIndex(id) else { return }
            for (n, pace) in zip(s[staffAt: i].indices, ["slow", "quick"]) { s[staffAt: i][n].raw["learn"] = .string(pace) }
        }
        ScenarioTests.play(&e, days: 14)
        var opened = 0
        for city in e.homeCountry.cities.map({ $0.id }) where opened < 2 {
            guard let listing = e.locationListings(companyID: id, cityID: city).first else { continue }
            if e.openLocation(companyID: id, cityID: city, listing: listing) == .ok { opened += 1 }
        }
        XCTAssertEqual(opened, 2)
        e.update { s, _, _ in for r in s.locationRecords(ofBusiness: id) { s.setBuildingDetail(r.ref, BuildingDetail.fitReady, nil) } }
        let co = try XCTUnwrap(e.state.company(id))
        let bd = try XCTUnwrap(e.data.catalog[co.type])
        let w = World(state: e.state, data: e.data)
        let demand = DemandModel.compute(co, bd, w)
        let rivals = try XCTUnwrap(demand.parts.first { $0.name == "rivals" }).value
        let beforeRivals = 281.9 / 0.7839
        XCTAssertEqual(demand.customers / rivals, beforeRivals, accuracy: beforeRivals * 0.02)
        XCTAssertEqual(CapacityModel.compute(co, bd, w).capacity, 516.2, accuracy: 516.2 * 0.02)
    }
}
