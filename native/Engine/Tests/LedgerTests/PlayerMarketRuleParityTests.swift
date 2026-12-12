import XCTest
import GameCore
import PlayerMarket

final class PlayerMarketRuleParityTests: XCTestCase {
    private func serverRules() throws -> [String: Double] {
        let repository = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let text = try String(contentsOf: repository.appendingPathComponent("supabase/migrations/0099_player_market_numbers.sql"), encoding: .utf8)
        var rules: [String: Double] = [:]
        for line in text.split(separator: "\n") where line.contains("('") && line.contains(", ") && line.hasPrefix("  ('") {
            let parts = line.split(whereSeparator: { "(),' ;".contains($0) })
            if parts.count >= 2, parts[0].contains("."), let value = Double(parts[1]) { rules[String(parts[0])] = value }
        }
        return rules
    }

    func testTheEngineAndTheServerShareTheMarketNumbers() throws {
        let rules = try serverRules()
        XCTAssertEqual(rules["band.low"], PriceBand.lowerFactor)
        XCTAssertEqual(rules["band.high"], PriceBand.upperFactor)
        XCTAssertEqual(rules["fee.rate"], SaleFee.rate)
        XCTAssertEqual(rules["listing.days"], Double(MarketCalendar.listingDurationDays))
        XCTAssertEqual(rules["reference.min_trades"], Double(ReferencePrice.minimumTrades))
        XCTAssertEqual(rules["lease.notice_months"], 1)
        XCTAssertEqual(Double(MarketCalendar.noticeDays), 30)
    }

    func testTheFeeAndTheBandMatchTheServerRounding() {
        XCTAssertEqual(SaleFee.onSale(of: 400), 12)
        XCTAssertEqual(SaleFee.onSale(of: 0.5), 0.02)
        XCTAssertTrue(PriceBand.contains(5, reference: 10))
        XCTAssertTrue(PriceBand.contains(20, reference: 10))
        XCTAssertFalse(PriceBand.contains(4.99, reference: 10))
        XCTAssertFalse(PriceBand.contains(20.01, reference: 10))
    }
}
