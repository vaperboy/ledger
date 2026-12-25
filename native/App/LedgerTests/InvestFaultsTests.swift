import XCTest
@testable import Ledger

@MainActor
final class InvestFaultsTests: XCTestCase {
    private func source(_ path: String) throws -> String {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Ledger").appendingPathComponent(path)
        return try String(contentsOf: url, encoding: .utf8)
    }

    func testListingsWithSeveralWordsHaveTheirOwnCodes() {
        let names = ["World Index", "Meridian Union Bank", "Crude oil", "Salmon"]
        XCTAssertEqual(Set(names.map(MarketCode.of)).count, names.count)
        XCTAssertEqual(MarketCode.of("World Index"), "WIDX")
    }

    func testRawMaterialsAreNotListedAsShares() throws {
        let exchange = try source("Features/Market/MarketExchange.swift")
        XCTAssertTrue(exchange.contains("board(\"Raw materials\", rows: goodRows"))
        XCTAssertTrue(exchange.contains("board(\"Other shares\", rows: shareRows"))
    }

    func testTheSmallChartTakesTheWidthItIsGivenAndKeepsItsRingInside() throws {
        let chart = try source("Design/Charts/MBSparkline.swift")
        XCTAssertFalse(chart.contains("minWidth: 64"))
        XCTAssertTrue(chart.contains("size.width - 5.9"))
    }

    func testWithNoFundsOpenThePageSaysSo() throws {
        let funds = try source("Features/Market/InvestFunds.swift")
        XCTAssertTrue(funds.contains("No funds are open right now."))
        XCTAssertFalse(funds.contains("Commit\")"))
    }

    func testAnEmptyVaultHasAPicture() {
        XCTAssertNotNil(LuxuryVaultSummary.emptyPicture)
    }

    func testAnAuctionHouseThatCouldNotBeReachedSaysSo() {
        XCTAssertEqual(AuctionWords.couldNotLoad, "The auctions could not load. Check your connection.")
        XCTAssertEqual(AuctionPillCash.shown(cash: 2_721.6, locked: 0), 2_721.6)
        XCTAssertEqual(AuctionPillCash.shown(cash: 100, locked: 300), 0)
    }

    func testTickerFiguresSayTheyAreForToday() throws {
        let ticker = try source("Features/Market/MarketTicker.swift")
        XCTAssertTrue(ticker.contains("\"World Index, today\""))
        XCTAssertTrue(ticker.contains("r.name + \", today\""))
    }

    func testAnEmptyPortfolioHasOneButton() throws {
        let page = try source("Features/Market/MarketInvest.swift")
        XCTAssertTrue(page.contains("if !s.positions.isEmpty || s.starter == nil { trade(s) }"))
        XCTAssertTrue(page.contains(", one share costs"))
    }
}
