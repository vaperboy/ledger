import XCTest
@testable import Ledger

@MainActor
final class StartWorldFaultTests: XCTestCase {
    private func source(_ path: String) throws -> String {
        let app: URL = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Ledger")
        return try String(contentsOf: app.appendingPathComponent(path), encoding: .utf8)
    }

    func testATipForAButtonInTheBottomBarSitsJustAboveItNotOnTheHeader() {
        let hole = CGRect(x: 16, y: 870, width: 400, height: 45)
        let top: CGFloat = MBSpotlight.bubbleTop(hole: hole, atBottom: false, bubble: 45, top: 8, height: 956, gap: 16)
        XCTAssertGreaterThan(top, 110)
        XCTAssertLessThanOrEqual(top + 45, hole.minY)
        XCTAssertEqual(MBSpotlight.bubbleTop(hole: nil, atBottom: true, bubble: 45, top: 8, height: 956, gap: 16), 8)
    }

    func testATipAtTheTopStaysBelowTheBackArrow() {
        let back = CGRect(x: 12, y: 4, width: 44, height: 44)
        let top: CGFloat = MBSpotlight.topClear(of: back, top: 8, bubble: 60, width: 402)
        XCTAssertGreaterThanOrEqual(top, back.maxY)
        XCTAssertEqual(MBSpotlight.topClear(of: nil, top: 8, bubble: 60, width: 402), 8)
        XCTAssertEqual(MBSpotlight.topClear(of: back.offsetBy(dx: 0, dy: 200), top: 8, bubble: 60, width: 402), 8)
        XCTAssertEqual(MBSpotlight.topClear(of: back.offsetBy(dx: -402, dy: 0), top: 8, bubble: 60, width: 402), 8)
    }

    func testTheTradePageShowsTheTradesOwnPicture() throws {
        XCTAssertTrue(try source("Features/Founding/FoundCompanySteps.swift").contains("TradeTilePicture(trade: choice.id"))
    }

    func testEveryCountryCardNamesItsMoney() {
        XCTAssertEqual(FounderSetupScreen.priceLine(code: "US", currency: "USD", region: "US"), "Your region, prices in USD")
        XCTAssertEqual(FounderSetupScreen.priceLine(code: "UK", currency: "GBP", region: "US"), "Prices in GBP")
    }

    func testSetupHasNoSlotItCanNeverFill() throws {
        XCTAssertTrue(try source("Features/Start/FounderSetupScreen.swift").contains("tradeLine: nil"))
    }

    func testTheGuideNamesButtonsByTheirWordsNotTheirColour() throws {
        let script: String = try source("Core/Coach/CoachScript.swift").lowercased()
        for colour in ["gold button", "blue button", "green button", "red button"] {
            XCTAssertFalse(script.contains(colour), colour)
        }
    }

    func testCountriesShowFlagsAndDifferentPayWords() throws {
        XCTAssertTrue(try source("Features/World/WorldCountries.swift").contains("Text(c.flag).mbText(.cardTitle)"))
        XCTAssertEqual(Set([0.4, 1.0, 1.6].map(WorldCountriesPage.earning)).count, 3)
    }

    func testTheRateRingsSayTheirLimitInPlainWords() throws {
        let page: String = try source("Features/World/PresidentScreen.swift")
        XCTAssertTrue(page.contains("highest \\(CivicWords.pct1(GovPolicy.transferRange.upperBound))"))
        XCTAssertFalse(page.contains("every tax"))
        XCTAssertTrue(try source("Features/World/WorldKit.swift").contains("premises.office-medium.1"))
    }

    func testNoVoteIsSaidInPlainWords() throws {
        let models: String = try source("Features/World/CivicModels.swift")
        XCTAssertFalse(models.contains("cycle opens soon after"))
        XCTAssertTrue(models.contains("There is no vote right now. The next one opens soon."))
    }
}
