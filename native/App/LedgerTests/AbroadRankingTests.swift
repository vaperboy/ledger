import XCTest
import Countries
@testable import Ledger

final class AbroadRankingTests: XCTestCase {
    private func line(_ code: String, cost: Double) -> AbroadSummary.OptionLine {
        AbroadSummary.OptionLine(code: code, name: code, flag: "", city: code, costText: "", cost: cost, weeks: 4, payAgainstHome: 0,
                                 note: "", blocked: nil, hasDesk: false, currencyCode: code)
    }

    private var options: [AbroadSummary.OptionLine] { [line("FR", cost: 40), line("NO", cost: 30), line("ES", cost: 10), line("DE", cost: 20)] }

    func testCheapestFirstUntilEveryCountryIsWorkedOut() {
        XCTAssertEqual(AbroadSummary.ranked(options, weekly: ["FR": 900]).map { $0.code }, ["ES", "DE", "NO", "FR"])
    }

    func testBestMonthlyResultFirstWhenAllAreWorkedOut() {
        let ranked = AbroadSummary.ranked(options, weekly: ["FR": 900, "NO": 700, "ES": -5, "DE": 100])
        XCTAssertEqual(ranked.map { $0.code }, ["FR", "NO", "DE", "ES"])
    }

    func testThreeRowsPlusTheChosenCountry() {
        let ranked = options
        XCTAssertEqual(AbroadSummary.shown(ranked, chosen: nil, all: false).map { $0.code }, ["FR", "NO", "ES"])
        XCTAssertEqual(AbroadSummary.shown(ranked, chosen: "DE", all: false).map { $0.code }, ["FR", "NO", "ES", "DE"])
        XCTAssertEqual(AbroadSummary.shown(ranked, chosen: nil, all: true).count, 4)
    }

    func testAMonthIsFiftyTwoWeeksOverTwelve() {
        XCTAssertEqual(AbroadSummary.monthly(120), 520, accuracy: 0.001)
    }

    func testPayAbroadIsComparedInOneCurrency() throws {
        let book = try CountryBook.bundled()
        let home: Double = try XCTUnwrap(book["UK"]).medianMonthlyWage
        let mexico: Double = try XCTUnwrap(book["MX"]).medianMonthlyWage
        XCTAssertGreaterThan(mexico / home, 0.05)
        let source = try String(contentsOf: URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Ledger/Features/Company/ExpandAbroadView.swift"), encoding: .utf8)
        XCTAssertFalse(source.contains("medianMonthlyWage * "), "Wages are already in one currency")
        XCTAssertFalse(source.contains("?? 0) * cur.rate"), "Wages are already in one currency")
    }
}
