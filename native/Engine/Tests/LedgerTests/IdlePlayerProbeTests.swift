import XCTest
import GameCore
@testable import Businesses
@testable import Simulation

final class IdlePlayerProbeTests: XCTestCase {
    func testOnlyNextDayWhenCustomersLeaveEveryWeek() throws {
        guard ProcessInfo.processInfo.environment["LEDGER_IDLE"] != nil else { return }
        for decay in [0.0, 0.7, 0.85] {
            for country in ["NO", "LT"] {
                for trade in ["cafe", "bakery", "boutique"] {
                    var e = try GameEngine.newTestGame(countryCode: country, playerName: "T", seed: 1, story: .fresh, tradeID: trade, companyName: "Idle", tutorial: true)
                    var red: Int? = nil, over: Int? = nil
                    for day in 0..<(60 * 7) {
                        if day % 7 == 0 {
                            let factor = max(0.0001, pow(decay == 0 ? 0.0001 : decay, Double(day / 7)))
                            e.update { s, _, _ in
                                let kept = s.companies[0].value(CompanyKey.modifiers).array.filter { $0["pin"].isNull }
                                s.companies[0].set(CompanyKey.modifiers, .array(kept + [.object(["k": .string("dem"), "m": .number(factor), "w": .number(2), "pin": .bool(true)])]))
                            }
                        }
                        e.nextDay()
                        if red == nil, PlayerDebt.cannotPay(e.state) { red = e.state.week }
                        if e.state.isGameOver || e.state.companies.allSatisfy({ !$0.status.isLive }) { over = e.state.week; break }
                    }
                    print("DECAY \(decay) \(country) \(trade): red week \(red.map(String.init) ?? "-") over week \(over.map(String.init) ?? "-")")
                }
            }
        }
    }

    func testOnlyNextDayFromTheRealStart() throws {
        guard ProcessInfo.processInfo.environment["LEDGER_IDLE"] != nil else { return }
        for country in ["NO", "LT"] {
            for trade in ["cafe", "bakery", "boutique"] {
                var e = try GameEngine.newTestGame(countryCode: country, playerName: "T", seed: 1, story: .fresh, tradeID: trade, companyName: "Idle", tutorial: true)
                var red: Int? = nil, over: Int? = nil
                var cashByWeek: [Int] = []
                for day in 0..<(60 * 7) {
                    e.nextDay()
                    if day % 7 == 6 { cashByWeek.append(Int(e.state.cash)) }
                    if red == nil, PlayerDebt.cannotPay(e.state) { red = e.state.week }
                    if e.state.isGameOver || e.state.companies.allSatisfy({ !$0.status.isLive }) { over = e.state.week; break }
                }
                print("IDLE \(country) \(trade): red week \(red.map(String.init) ?? "-") over week \(over.map(String.init) ?? "-") cash by week \(cashByWeek.prefix(12).map(String.init).joined(separator: ","))")
            }
        }
    }
}
