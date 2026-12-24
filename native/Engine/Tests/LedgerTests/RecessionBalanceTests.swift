import XCTest
import GameCore
@testable import Businesses
import Simulation

final class RecessionBalanceTests: XCTestCase {
    static let start = 56
    static let end = 82

    static func demand(week: Int, recession: Bool) -> (phase: String, next: String?, demand: Double) {
        guard recession, week >= start - 14 else { return ("steady", nil, 1) }
        if week < start { return ("slowdown", "recession", max(0.95, 1 - 0.01 * Double(week - (start - 14) + 1))) }
        if week < end { return ("recession", nil, max(0.875, 0.95 - 0.01 * Double(week - start + 1))) }
        return ("steady", nil, min(1, 0.875 + 0.01 * Double(week - end + 1)))
    }

    static func board(_ country: String, week: Int, recession: Bool) -> WorldEconomyBoard {
        let now = demand(week: week, recession: recession)
        var row: [String: JSONValue] = ["country": .string(country), "phase": .string(now.phase), "demand": .number(now.demand), "policyRate": 0.0425, "inflation": 0.025]
        if let next = now.next { row["nextPhase"] = .string(next) }
        return WorldEconomyBoard(json: .object(["countries": .array([.object(row)])]))
    }

    struct Run {
        var revenue = 0.0
        var units = 0.0
        var profit = 0.0
        var cash = 0.0
        var status = ""
    }

    static func run(_ trade: String, seed: Int, recession: Bool) throws -> Run {
        var out = Run()
        var company = 0
        let result = try BalanceProbeTests.play(trade: trade, seed: seed, years: 3) { e, week in
            e.useSharedEconomy(board("UK", week: week, recession: recession))
            if company == 0 { company = e.state.companies.first?.id ?? 0 }
            guard let co = e.state.company(company), week > start + 12, week <= end else { return }
            out.revenue += co.lastWeekRevenue
            out.units += co.lastWeekUnits
        }
        out.profit = result?.profitY3 ?? 0
        out.cash = result?.cash ?? 0
        out.status = result?.status ?? "none"
        return out
    }

    func testPrintWhatARecessionDoesToSensiblyRunBusinesses() throws {
        guard ProcessInfo.processInfo.environment["LEDGER_BALANCE"] != nil else { return }
        let trades = ProcessInfo.processInfo.environment["LEDGER_TRADES"]?.split(separator: ",").map(String.init) ?? ["cafe", "grocery", "boutique", "gym"]
        for trade in trades {
            for seed in [11, 12, 13] {
                let calm = try Self.run(trade, seed: seed, recession: false)
                let hard = try Self.run(trade, seed: seed, recession: true)
                func change(_ a: Double, _ b: Double) -> String { a == 0 ? "-" : String(format: "%+.1f%%", (b / a - 1) * 100) }
                print("RECESSION \(trade) seed \(seed): sales \(Int(calm.revenue)) -> \(Int(hard.revenue)) (\(change(calm.revenue, hard.revenue))) units \(change(calm.units, hard.units))"
                      + " y3 profit \(Int(calm.profit)) -> \(Int(hard.profit)) cash \(Int(calm.cash)) -> \(Int(hard.cash)) status \(calm.status) -> \(hard.status)")
                XCTAssertNotEqual(hard.status, "bust")
                if calm.status == "open" { XCTAssertEqual(hard.status, "open") }
            }
        }
    }
}
