import XCTest
import GameCore
@testable import Businesses
@testable import Simulation

final class BusinessHealthTests: XCTestCase {
    private func shop(months: Int, profit: Double, status: CompanyStatus = .open) throws -> (GameEngine, Int) {
        var e = try ScenarioTests.engine("UK", seed: 21)
        let id = ScenarioTests.start(&e, "cafe")
        e.update { s, _, _ in
            guard let i = s.companyIndex(id) else { return }
            s.companies[i].status = status
            s.companies[i].activityHistory = (0..<months).map { ActivityMonth(monthIndex: $0, revenue: 60_000, profit: profit, retained: 0) }
        }
        return (e, id)
    }

    private func node(_ e: GameEngine, _ id: Int) throws -> StructureNode {
        try XCTUnwrap(e.structureTree().first { $0.companyID == id })
    }

    func testANewBusinessThatLosesMoneyIsNeverShownGreen() throws {
        let (e, id) = try shop(months: 1, profit: -9_000)
        let green: [BusinessHealth] = [.thriving, .healthy, .fresh]
        XCTAssertFalse(green.contains(try node(e, id).health))
    }

    func testANewBusinessThatMakesMoneyIsShownNew() throws {
        let (e, id) = try shop(months: 1, profit: 9_000)
        XCTAssertEqual(try node(e, id).health, .fresh)
    }

    func testCompetitorsUseTheSameSixWords() {
        XCTAssertEqual(BusinessHealth.competitor(fortune: 2, trouble: Competitors.troubleFortune), .thriving)
        XCTAssertEqual(BusinessHealth.competitor(fortune: 1, trouble: Competitors.troubleFortune), .healthy)
        XCTAssertEqual(BusinessHealth.competitor(fortune: 0.5, trouble: Competitors.troubleFortune), .tight)
        XCTAssertEqual(BusinessHealth.competitor(fortune: 0.1, trouble: Competitors.troubleFortune), .struggling)
        XCTAssertEqual(BusinessHealth.allCases.map(\.title), ["New", "Setting up", "Struggling", "Tight", "Healthy", "Thriving"])
    }

    func testServerWordsDecodeAndEncodeWithoutLosingTheColour() throws {
        let decoded = try JSONDecoder().decode([BusinessHealth].self, from: Data(#"["new","steady","growing","thriving","struggling","tight","healthy","setup"]"#.utf8))
        XCTAssertEqual(decoded, [.fresh, .healthy, .healthy, .thriving, .struggling, .tight, .healthy, .setup])
        let words = try BusinessHealth.allCases.map { String(decoding: try JSONEncoder().encode($0), as: UTF8.self) }
        XCTAssertEqual(words, ["\"new\"", "\"setup\"", "\"struggling\"", "\"tight\"", "\"healthy\"", "\"thriving\""])
        for health in BusinessHealth.allCases {
            let wire = try JSONEncoder().encode([health])
            XCTAssertEqual(try JSONDecoder().decode([BusinessHealth].self, from: wire), [health])
        }
    }
}
