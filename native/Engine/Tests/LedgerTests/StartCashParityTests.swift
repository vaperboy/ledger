import XCTest
import GameCore
import Countries
@testable import Simulation

final class StartCashParityTests: XCTestCase {
    private func serverRows() throws -> [String: (amount: Double, currency: String)] {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("supabase/migrations/0137_online_only_money.sql")
        let text = try String(contentsOf: url, encoding: .utf8)
        var rows: [String: (amount: Double, currency: String)] = [:]
        for line in text.split(separator: "\n") {
            let parts = line.split(whereSeparator: { "(),' ".contains($0) }).map(String.init)
            guard parts.count >= 3, parts[0].count == 2, parts[0] == parts[0].uppercased(), let amount = Double(parts[1]) else { continue }
            rows[parts[0]] = (amount, parts[2])
        }
        return rows
    }

    func testTheServerStartCashIsTheCashANewGameStartsWith() throws {
        let rows = try serverRows()
        let (data, _, _) = try GameEngine.loadResources()
        XCTAssertFalse(rows.isEmpty)
        for country in data.countries.countries {
            let e = try GameEngine.newGame(countryCode: country.code, playerName: "P", seed: 1)
            let server = try XCTUnwrap(rows[country.code], "no server start cash for \(country.code)")
            XCTAssertEqual(server.amount, e.state.openingCash, accuracy: 0.01, country.code)
            XCTAssertEqual(server.currency, country.currencyCode, country.code)
        }
        XCTAssertEqual(rows.count, data.countries.countries.count)
    }
}
