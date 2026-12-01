import XCTest
import GameCore
import Finance
import Businesses
@testable import Simulation

final class BackgroundDayTests: XCTestCase {

    private static func started() throws -> (GameEngine, Int) {
        var e = try GameEngine.newGame(countryCode: "UK", playerName: "Test", seed: 4242)
        DeterminismSavesDatesTests.fund(&e)
        let id = DeterminismSavesDatesTests.start(&e, "cafe")
        return (e, id)
    }

    private func assertSame(_ x: GameEngine, _ y: GameEngine, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertEqual(x.state.companies, y.state.companies, file: file, line: line)
        XCTAssertEqual(x.state.cash, y.state.cash, file: file, line: line)
        XCTAssertEqual(x.state.week, y.state.week, file: file, line: line)
        XCTAssertEqual(x.state.day, y.state.day, file: file, line: line)
        XCTAssertEqual(x.state.inbox.map(\.id), y.state.inbox.map(\.id), file: file, line: line)
        XCTAssertEqual(x.state.loans, y.state.loans, file: file, line: line)
    }

    func testADayInATaskMatchesADayInPlace() async throws {
        var (a, _) = try Self.started()
        let b = a
        for _ in 0..<14 { _ = a.nextDay() }
        let out = await Task.detached { var c = b; for _ in 0..<14 { _ = c.nextDay() }; return c }.value
        assertSame(a, out)
    }

    func testPreviewsOnAnotherThreadDoNotTouchTheDay() async throws {
        let (e, firstCompanyID) = try Self.started()
        let day = e
        let preview = e
        let task = Task.detached { var c = day; for _ in 0..<14 { _ = c.nextDay() }; return c }
        for _ in 0..<2_000 {
            var p = preview
            p.update { s, _, _ in
                AccountingLedger.note(category: "test", label: "preview")
                Ledger.move(&s, .company(firstCompanyID), 1, why: "preview")
            }
        }
        var expected = e
        for _ in 0..<14 { _ = expected.nextDay() }
        assertSame(expected, await task.value)
    }
}
