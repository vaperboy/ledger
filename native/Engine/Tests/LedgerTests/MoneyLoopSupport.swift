import XCTest
import GameCore
import Countries
import Finance
@testable import Businesses
@testable import Events
@testable import Simulation

struct MoneyLoopBook {
    var cash: Double
    var worth: Double
}

enum MoneyLoop {
    static let tolerance = 1.0

    static func rich(seed: Int = 92, country: String = "UK", cash: Double = 900_000_000) throws -> GameEngine {
        var e = try GameEngine.newTestGame(countryCode: country, playerName: "Tester", seed: seed)
        e.update { s, _, _ in Ledger.move(&s, cash, why: "Test funds") }
        return e
    }

    static func withShop(trade: String = "cafe", seed: Int = 92, country: String = "UK") throws -> (GameEngine, Int) {
        var e = try rich(seed: seed, country: country)
        let id = ScenarioTests.start(&e, trade)
        for _ in 0..<70 where e.state.company(id)?.status != .open { ScenarioTests.play(&e, days: 1) }
        return (e, id)
    }

    static func book(_ e: GameEngine) -> MoneyLoopBook { MoneyLoopBook(cash: e.state.cash, worth: e.netWorth.total) }

    static func money(_ x: Double) -> String { String(format: "%.2f", x) }

    static func noGain(_ what: String, from a: MoneyLoopBook, to b: MoneyLoopBook, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertLessThanOrEqual(b.cash, a.cash + tolerance, "\(what): cash went from \(money(a.cash)) to \(money(b.cash)), a gain of \(money(b.cash - a.cash))", file: file, line: line)
        XCTAssertLessThanOrEqual(b.worth, a.worth + tolerance, "\(what): net worth went from \(money(a.worth)) to \(money(b.worth)), a gain of \(money(b.worth - a.worth))", file: file, line: line)
    }
}
