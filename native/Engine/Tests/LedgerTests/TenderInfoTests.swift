import XCTest
import GameCore
import Businesses
import Simulation

final class TenderInfoTests: XCTestCase {
    func testRivalCountIsAWordScale() {
        func t(_ n: Int) -> ProjectTenders.Tender { ProjectTenders.Tender(raw: ["rivals": .number(Double(n))]) }
        XCTAssertEqual([0, 1, 2, 3, 4, 5, 9].map { ProjectTenders.rivalScale(t($0)) }, ["None", "A few", "A few", "Several", "Several", "Many", "Many"])
    }

    func testCostEstimateIsListPriceTimesMaterialAndSubcontractShare() throws {
        var e = try ScenarioTests.engine()
        let id = ScenarioTests.start(&e, "construction")
        var est: Double?
        var share = 0.0
        e.update { s, data, _ in
            let co = s.company(id)!
            let t = ProjectTenders.Tender(raw: ["val": 200_000, "rivals": 3])
            est = ProjectTenders.costEstimate(t, co, data: data)
            let tw = data.catalog["construction"]!.traits
            share = (tw["mat"] ?? 0.5) + (tw["sub"] ?? 0)
        }
        let cost = try XCTUnwrap(est)
        XCTAssertEqual(cost, (200_000 * share).rounded(), accuracy: 1)
        XCTAssertGreaterThan(cost, 0)
        XCTAssertLessThan(cost, 200_000, "a job that costs more than it pays would not be worth bidding at list price")
    }

    func testWinChanceFallsAsThePriceRisesAndDoesNotTellTheRivalCount() throws {
        var e = try ScenarioTests.engine()
        let id = ScenarioTests.start(&e, "construction")
        e.update { s, _, _ in
            let co = s.company(id)!
            var st: [String: JSONValue] = ["L": .array([]), "hist": .object([:]), "auto": .object([:])]
            st["L"] = .array([3, 4].map { n in
                .object(["id": .number(Double(9000 + n)), "rivals": .number(Double(n)), "wP": 0.7, "due": .number(Double(s.week + 3)), "type": .string(co.type),
                         "cc": .string(co.countryCode), "bids": .array([])])
            })
            s.rest["tnd56"] = .object(st)
        }
        let chances = try [0.85, 0.95, 1.0, 1.1].map { try XCTUnwrap(e.tenderChance(companyID: id, tenderID: 9003, priceFactor: $0, higherQuality: false)) }
        XCTAssertEqual(chances, chances.sorted(by: >))
        XCTAssertGreaterThan(chances[0], chances[3])
        XCTAssertTrue(chances.allSatisfy { (0...1).contains($0) })
        let quality = try XCTUnwrap(e.tenderChance(companyID: id, tenderID: 9003, priceFactor: 1.0, higherQuality: true))
        XCTAssertGreaterThanOrEqual(quality, chances[2])
        let other = try XCTUnwrap(e.tenderChance(companyID: id, tenderID: 9004, priceFactor: 1.0, higherQuality: false))
        XCTAssertEqual(other, chances[2], accuracy: 0.05)
        XCTAssertNil(e.tenderChance(companyID: id, tenderID: 1, priceFactor: 1.0, higherQuality: false))
    }

    func testWorkWeeksAreAnOrderedRange() throws {
        var e = try ScenarioTests.engine()
        let id = ScenarioTests.start(&e, "construction")
        let weeks = try XCTUnwrap(e.tenderWorkWeeks(companyID: id))
        XCTAssertGreaterThanOrEqual(weeks.lowerBound, 2)
        XCTAssertGreaterThan(weeks.upperBound, weeks.lowerBound)
    }

    func testDevelopmentOutlookCountsLandBuildingAndLoan() throws {
        var e = try ScenarioTests.engine()
        let id = ScenarioTests.start(&e, "realdev")
        e.update { s, _, _ in if let i = s.companyIndex(id) { s.companies[i].status = .open } }
        XCTAssertEqual(e.startDevelopment(companyID: id, size: 0.4, financed: false), .started)
        let p = try XCTUnwrap(e.projectBoard(companyID: id)?.developments.first)
        let o = try XCTUnwrap(e.developmentOutlook(companyID: id, projectID: p.id))
        XCTAssertEqual(o.spent, p.land, accuracy: 1)
        XCTAssertEqual(o.expectedCost, p.land + p.build, accuracy: 1)
        XCTAssertGreaterThan(o.expectedSales, 0)
        XCTAssertEqual(o.expectedKeep, o.expectedSales - o.expectedCost, accuracy: 0.001)
        XCTAssertEqual(o.loanStart, 0)
    }
}
