import XCTest
import GameCore
@testable import Businesses
@testable import Simulation

final class HiringPaybackTests: XCTestCase {
    private let weeks = 26
    private let turnedAway = 1.6

    private func money(_ e: GameEngine) -> Double { e.netWorth.total - e.netWorth.companies + (e.state.companies.first?.cash ?? 0) }

    private func run(trade: String, country: String, seed: Int, hires: Bool) throws -> (money: Double, staff: Int) {
        var e = try GameEngine.newGame(countryCode: country, playerName: "Sim", seed: seed, story: .fresh, tradeID: trade, companyName: "Sim", tutorial: false)
        var tending = ShopTending(levers: hires ? "h" : "")
        for day in 0..<(weeks * 7) {
            if day % 7 == 0 {
                ShopTending.pinDemand(&e, share: turnedAway)
                if day > 0 { tending.week(&e) }
            }
            e.ensureDayCard()
            if let card = e.pendingDecision, !card.options.isEmpty { e.deferDecision(messageID: card.id) }
            if e.dayOffer != nil { e.answerDayOffer(take: false) }
            let r = e.nextDay()
            if r.gameOver || e.state.isGameOver { break }
        }
        return (money(e), e.state.companies.first?.staff.count ?? 0)
    }

    func testAFullShopThatHiresBeatsOneThatDoesNot() throws {
        for trade in ["cafe", "foodtruck"] {
            var gains: [Double] = []
            var lines: [String] = []
            for country in ["UK", "US", "NO"] {
                for seed in 1...2 {
                    let alone = try run(trade: trade, country: country, seed: seed, hires: false)
                    let hired = try run(trade: trade, country: country, seed: seed, hires: true)
                    XCTAssertGreaterThan(hired.staff, alone.staff, "\(trade) \(country) seed \(seed): the full shop never hired")
                    gains.append(hired.money - alone.money)
                    lines.append("\(trade) \(country) seed \(seed): \(Int(hired.money - alone.money))")
                }
            }
            print("HIRING " + lines.joined(separator: "; "))
            XCTAssertGreaterThanOrEqual(gains.filter { $0 > 0 }.count, gains.count - 1, "\(trade): hiring lost money in a shop turning customers away: " + lines.joined(separator: "; "))
            XCTAssertGreaterThan(gains.sorted()[gains.count / 2], 0, "\(trade): " + lines.joined(separator: "; "))
        }
    }
}
