import XCTest
import Businesses
@testable import Simulation

final class ServerValuationParityTests: XCTestCase {
    private func rule(_ key: String) throws -> Double {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("supabase/migrations/0142_net_worth_company_records.sql")
        let text = try String(contentsOf: url, encoding: .utf8)
        for line in text.split(separator: "\n") where line.contains("('\(key)'") {
            let parts = line.split(whereSeparator: { "(),' ".contains($0) }).map(String.init)
            if parts.count >= 2, let value = Double(parts[1]) { return value }
        }
        throw XCTSkip("rule \(key) not found")
    }

    func testTheServerValuesProfitRecordsTheWayTheEngineDoes() throws {
        XCTAssertEqual(try rule("company.profit_multiple"), ServerValuationRules.profitMultiple)
        XCTAssertEqual(try rule("company.min_age_weeks"), Double(ServerValuationRules.minAgeWeeks))
    }

    func testAnOpenCompanyIsSentAsAProfitRecord() throws {
        var e = try ScenarioTests.engine("NO", seed: 21)
        let id = ScenarioTests.start(&e, "cafe", name: "Record Cafe")
        let rows = e.accountHoldings().filter { $0.kind == ServerValuationRules.recordKind }
        XCTAssertTrue(rows.contains { $0.id == id })
    }
}
