import XCTest
@testable import Ledger

@MainActor
final class ManagerHiringPagesTests: XCTestCase {
    private func source(_ path: String) throws -> String {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Ledger")
        return try String(contentsOf: root.appendingPathComponent(path), encoding: .utf8)
    }

    func testBothWaysIntoTheManagerPageReadTheSavedShortlist() throws {
        for path in ["Features/Staff/ManagerHomeRow.swift", "Features/Staff/ManagerPage.swift"] {
            XCTAssertFalse(try source(path).replacingOccurrences(of: "candidates: $assistantCandidates", with: "").contains("candidates: $"), path)
        }
        XCTAssertTrue(try source("Features/Staff/ManagerPage.swift").contains("e.successorCandidates(companyID: cid)"))
    }

    func testThePayOfferIsItsOwnPageWithOneSendButton() throws {
        let talk: String = try source("Features/Staff/HireTalkView.swift")
        XCTAssertTrue(talk.contains("struct HireOfferPage"))
        XCTAssertTrue(talk.contains("Send the offer"))
        XCTAssertTrue(talk.contains("Chance of a yes"))
        XCTAssertTrue(talk.contains("month in all"))
        XCTAssertFalse(talk.contains("Understood. Thank you for your time."))
        XCTAssertFalse(talk.contains("The going rate"))
    }

    func testThePickTitlesArePlain() {
        XCTAssertEqual(HireTalkSummary.simplePicks.map { $0.title }, ["Below usual", "The usual", "Above usual"])
    }

    func testTheManagerPageUsesPlainWords() {
        XCTAssertEqual(ManagerPage.moodWords("Content"), "Fine")
        XCTAssertEqual(ManagerPage.moodWords("Happy"), "Happy")
        XCTAssertEqual(ManagerPage.resultWords(-1), "lost this week")
        XCTAssertEqual(ManagerPage.resultWords(1), "profit this week")
    }

    func testDismissalAsksBeforeItHappens() throws {
        let page: String = try source("Features/Staff/ManagerPage.swift")
        XCTAssertFalse(page.contains("Skill \\(Words"))
        let manage = try XCTUnwrap(page.range(of: "private func manage("))
        let report = try XCTUnwrap(page.range(of: "private var reportPage"))
        XCTAssertFalse(page[manage.lowerBound..<report.lowerBound].contains("replaceControl("))
        XCTAssertFalse(page.contains("Run a search to see candidates."))
    }

    func testTheManagerPortraitIsNotStretchedAndDismissIsOffTheMainPage() throws {
        let page: String = try source("Features/Staff/ManagerPage.swift")
        XCTAssertFalse(page.contains("PersonCutout"))
        let main = try XCTUnwrap(page.range(of: "private func manage("))
        let report = try XCTUnwrap(page.range(of: "private var reportPage"))
        XCTAssertFalse(page[main.lowerBound..<report.lowerBound].contains("manager-replace"))
    }
}
