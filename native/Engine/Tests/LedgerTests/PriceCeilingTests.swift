import XCTest
import GameCore
@testable import Businesses
@testable import Simulation

final class PriceCeilingTests: XCTestCase {
    private let trades = ["bakery", "barber", "boutique", "cafe", "carclean", "cleaning", "foodtruck", "handy", "kiosk", "photo", "webdev"]
    private let listCeiling = 1.3
    private let yearlyCap = 0.5

    private func play(_ trade: String, _ country: String, seed: Int, weeks: Int, levers: String) throws -> (engine: GameEngine, start: Double) {
        var e = try GameEngine.newTestGame(countryCode: country, playerName: "Sim", seed: seed, story: .fresh, tradeID: trade, companyName: "Sim", tutorial: false)
        let start = e.netWorth.total
        var tending = ShopTending(levers: levers)
        for day in 0..<(weeks * 7) {
            if day % 7 == 0, day > 0 { tending.week(&e) }
            e.ensureDayCard()
            if let card = e.pendingDecision, !card.options.isEmpty { e.deferDecision(messageID: card.id) }
            if e.dayOffer != nil { e.answerDayOffer(take: false) }
            let r = e.nextDay()
            if r.gameOver || e.state.isGameOver { break }
        }
        return (e, start)
    }

    func testTheMostProfitablePriceSitsNearTheListPrice() throws {
        for trade in trades {
            let e = try play(trade, "UK", seed: 1, weeks: 8, levers: "").engine
            let co = try XCTUnwrap(e.state.companies.first)
            let bd = try XCTUnwrap(e.data.catalog[co.type])
            let levels: [Double] = stride(from: 0.0, through: 3.0, by: 0.25).map { $0 }
            let best = try XCTUnwrap(levels.max { ShopTending.contribution(e, co, bd, level: $0) < ShopTending.contribution(e, co, bd, level: $1) })
            let multiplier = e.data.balance.priceMultiplier(level: best)
            XCTAssertLessThanOrEqual(multiplier, listCeiling + 0.001, "\(trade): profit peaks at \(multiplier)x the list price")
        }
    }

    func testTendedShopsStayUnderTheYearlyCap() throws {
        for trade in trades {
            var changes: [Double] = []
            for country in ["UK", "NO", "US", "DE", "JP"] {
                for seed in 1...2 {
                    let r = try play(trade, country, seed: seed, weeks: 52, levers: "pask")
                    changes.append((r.engine.netWorth.total - r.start) / abs(r.start))
                }
            }
            let sorted = changes.sorted()
            let median = (sorted[sorted.count / 2 - 1] + sorted[sorted.count / 2]) / 2
            XCTAssertLessThan(median, yearlyCap, "\(trade): a tended shop grew \(sorted.map { String(format: "%+.2f", $0) }) in a year")
        }
    }
}
