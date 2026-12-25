import XCTest
import GameCore
import Finance
@testable import Businesses
@testable import Simulation

final class LicenceFactsTests: XCTestCase {
    private func cafe() throws -> (GameEngine, Int) {
        var e = try ScenarioTests.engine("UK", seed: 11)
        e.update { s, _, _ in Ledger.move(&s, 80_000_000, why: "Test funds") }
        let id = ScenarioTests.start(&e, "cafe")
        for _ in 0..<10 { _ = e.nextDay() }
        XCTAssertEqual(e.state.company(id)?.status, .open)
        return (e, id)
    }

    func testTheCountIsTheSameAsTheListedLicences() throws {
        let (e, id) = try cafe()
        let lines = e.licences(companyID: id)
        let count = e.licenceCount(companyID: id)
        XCTAssertFalse(lines.isEmpty)
        XCTAssertEqual(count.total, lines.count)
        XCTAssertEqual(count.held, lines.filter { $0.form.status == "ok" }.count)
    }

    func testTwoLicencesForOneThingSayThatBothAreNeeded() throws {
        let (e, id) = try cafe()
        let lines = e.licences(companyID: id)
        for line in lines {
            let twins = lines.filter { $0.id != line.id && !Set($0.unlocks).isDisjoint(with: line.unlocks) }
            for twin in twins {
                XCTAssertTrue(line.together.contains(twin.form.name), line.id)
            }
        }
    }
}
