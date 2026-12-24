import XCTest
import GameCore
import Production
@testable import Businesses
@testable import Simulation

final class MakingReadsTests: XCTestCase {
    func testWeeksLeftFollowsTheWeeklyBuildStep() throws {
        var sw: JSONValue = .object(["phase": "build", "prog": 0, "devs": 3, "selfH": 0, "cust": 0, "revW": 0])
        let expected = try XCTUnwrap(SoftwareProducts.weeksLeft(progress: 0, coders: 3, selfHours: 0, quality: 0.5))
        var trust = 0.0
        var random = DeterministicRandom(seed: 1)
        var weeks = 0
        while sw["phase"].string != "live" && weeks < 100 {
            _ = SoftwareProducts.step(&sw, name: "Tilly", quality: 0.5, trust: &trust, burn: 1, random: &random, scale: { $0 })
            weeks += 1
        }
        XCTAssertEqual(weeks, expected)
    }

    func testNobodyBuildingHasNoFinishDate() {
        XCTAssertNil(SoftwareProducts.weeksLeft(progress: 0.2, coders: 0, selfHours: 0, quality: 0.5))
        XCTAssertNil(SoftwareProducts.weeksLeft(progress: 1, coders: 2, selfHours: 0, quality: 0.5))
    }

    func testSoftwareOutlookCountsYourOwnCompaniesAndWhatTheyPay() throws {
        var e = try ScenarioTests.engine("UK", seed: 11)
        let maker = ScenarioTests.start(&e, "webdev")
        let buyer = ScenarioTests.start(&e, "cafe")
        e.update { s, d, _ in
            if let i = s.companyIndex(maker) { s.companies[i].status = .open }
            _ = SoftwareProducts.start(&s, companyID: maker, type: "shop", model: "sub", coders: 2, data: d)
        }
        let before = try XCTUnwrap(e.softwareOutlook(companyID: maker))
        XCTAssertEqual(before.ownCompanies, 0)
        XCTAssertEqual(before.ownMonthly, 0)
        XCTAssertNotNil(before.weeksLeft)
        e.update { s, _, _ in
            var records = s.equipmentRecords(of: buyer)
            let key = records.object.keys.sorted().first ?? "till"
            var record = records[key].isNull ? JSONValue.object(["n": 1]) : records[key]
            record["ownF"] = .number(Double(maker))
            record["sub"] = .object(["fee": 116])
            records[key] = record
            s.setEquipmentRecords(records, for: buyer)
        }
        let after = try XCTUnwrap(e.softwareOutlook(companyID: maker))
        XCTAssertEqual(after.ownCompanies, 1)
        XCTAssertEqual(after.ownMonthly, 116)
    }

    func testAFarmLineKnowsItsCostAndItsBestSeason() throws {
        var e = try ScenarioTests.engine("UK", seed: 11)
        let id = ScenarioTests.start(&e, "farm")
        for _ in 0..<14 { _ = e.nextDay() }
        let line = try XCTUnwrap(FarmFactory.lines(e.state, companyID: id).first)
        let outlook = try XCTUnwrap(e.lineOutlook(line: line.id))
        XCTAssertGreaterThan(try XCTUnwrap(outlook.costEach), 0)
        XCTAssertEqual(outlook.season, ProductionSeason(week: e.state.week))
        XCTAssertGreaterThanOrEqual(outlook.bestYield, outlook.seasonYield)
        XCTAssertNil(e.lineOutlook(line: -1))
    }
}
