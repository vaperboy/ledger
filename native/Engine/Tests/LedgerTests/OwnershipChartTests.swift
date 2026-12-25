import XCTest
import GameCore
import Ventures
import Events
@testable import Simulation

final class OwnershipChartTests: XCTestCase {
    private func game() throws -> (GameEngine, Int) {
        var e = try ScenarioTests.engine("UK", seed: 21)
        let id = ScenarioTests.start(&e, "cafe")
        return (e, id)
    }

    private func node(_ e: GameEngine, _ id: String) throws -> OwnershipNode {
        try XCTUnwrap(e.ownershipChart().first { $0.id == id })
    }

    func testHoldSplitsAtHalfAndAFifth() {
        XCTAssertEqual(OwnershipHold.of(percent: 100), .control)
        XCTAssertEqual(OwnershipHold.of(percent: 50.01), .control)
        XCTAssertEqual(OwnershipHold.of(percent: 50), .influence)
        XCTAssertEqual(OwnershipHold.of(percent: 20), .influence)
        XCTAssertEqual(OwnershipHold.of(percent: 19.99), .passive)
    }

    func testACompanyHangsUnderYouWithYourShare() throws {
        var (e, id) = try game()
        e.update { s, _, _ in
            guard let i = s.companyIndex(id) else { return }
            s.companies[i].ownership = 40
        }
        let n = try node(e, "co:\(id)")
        XCTAssertEqual(n.parentID, OwnershipNode.youID)
        XCTAssertEqual(n.percent, 40, accuracy: 0.001)
        XCTAssertEqual(n.hold, .influence)
    }

    func testAStakeInSomeoneElsesCompanyIsShown() throws {
        var (e, _) = try game()
        e.update { s, _, _ in
            s.rest[StateKey.minorityStakes] = .array([.object(["id": .number(7), "name": .string("Arrow Apps"), "pct": .number(12), "val": .number(1_000), "yld": .number(0.05)])])
        }
        let n = try node(e, "stake:7")
        XCTAssertEqual(n.parentID, OwnershipNode.youID)
        XCTAssertEqual(n.name, "Arrow Apps")
        XCTAssertEqual(n.hold, .passive)
    }

    func testACompanyHeldThroughAVentureHangsUnderTheVentureWithYourRealShare() throws {
        var (e, id) = try game()
        e.update { s, _, _ in
            var world = s.ventureWorld
            let table = VentureCapTable(holdings: [VentureHolding(owner: s.playerOwner, shares: 60), VentureHolding(owner: .player("Sam"), shares: 40)])
            world.ventures.append(Venture(id: VentureID(rawValue: 3), name: "Harbour Partners", homeCountry: "UK", cash: 0, capTable: table, foundedWeek: 0,
                                          company: VentureCompanyStake(companyID: id, runner: s.playerOwner, bookValue: 1_000)))
            s.ventureWorld = world
        }
        let venture = try node(e, "venture:3")
        XCTAssertEqual(venture.parentID, OwnershipNode.youID)
        XCTAssertEqual(venture.percent, 60, accuracy: 0.001)
        let company = try node(e, "co:\(id)")
        XCTAssertEqual(company.parentID, "venture:3")
        XCTAssertEqual(company.percent, 60, accuracy: 0.001)
        XCTAssertEqual(company.hold, .control)
    }
}
