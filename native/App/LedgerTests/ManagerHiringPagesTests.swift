import XCTest
@testable import Ledger

@MainActor
final class ManagerHiringPagesTests: XCTestCase {
    private func source(_ path: String) throws -> String {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Ledger")
        return try String(contentsOf: root.appendingPathComponent(path), encoding: .utf8)
    }

    func testBothWaysIntoTheManagerPageReadTheSavedShortlist() throws {
        for path in ["Features/Staff/ManagerHomeRow.swift", "Features/Company/CompanySettingsScreen.swift", "Features/Staff/ManagerPage.swift"] {
            XCTAssertFalse(try source(path).contains("candidates: $"), path)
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
        XCTAssertEqual(HireTalkSummary.simplePicks.map { $0.title }, ["Pay less than most", "Pay what most pay", "Pay more than most"])
    }

    func testTheManagerPageUsesPlainWords() {
        XCTAssertEqual(ManagerPage.moodWords("Content"), "Fine")
        XCTAssertEqual(ManagerPage.moodWords("Happy"), "Happy")
        XCTAssertEqual(ManagerPage.resultWords(-1), "lost a week")
        XCTAssertEqual(ManagerPage.resultWords(1), "profit a week")
        XCTAssertEqual(ManagerPage.skillLine(company: "Fjordlund", level: "Strong"), "Runs Fjordlund \u{00B7} good at the job")
    }

    func testTheManagerPortraitIsNotStretchedAndDismissIsOffTheMainPage() throws {
        let page: String = try source("Features/Staff/ManagerPage.swift")
        XCTAssertFalse(page.contains("PersonCutout"))
        XCTAssertFalse(page.contains("Skill \\(Words"))
        let manage = try XCTUnwrap(page.range(of: "private func manage("))
        let report = try XCTUnwrap(page.range(of: "private var reportPage"))
        XCTAssertFalse(page[manage.lowerBound..<report.lowerBound].contains("replaceControl("))
        XCTAssertFalse(page.contains("Run a search to see candidates."))
    }
}
