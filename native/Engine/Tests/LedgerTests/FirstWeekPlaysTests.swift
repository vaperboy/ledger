import XCTest
import GameCore
@testable import Businesses
@testable import Simulation

final class FirstWeekPlaysTests: XCTestCase {
    private func play(_ trade: String, country: String, city: String?, channel: SalesChannel?) throws -> (customers: Double, revenue: Double, cards: Int) {
        let (data, _, _) = try GameEngine.loadResources()
        let cityID = city.flatMap { n in data.countries[country]?.cities.first { $0.name == n }?.id }
        var e = try GameEngine.newGame(countryCode: country, playerName: "T", cityID: cityID, seed: 11, story: .fresh, tradeID: trade, companyName: "First", tutorial: true, channel: channel)
        var customers = 0.0, revenue = 0.0, cards = 0
        for _ in 0..<14 {
            if let card = e.pendingDecision, card.actionID == DayMoves.action, !card.options.isEmpty { cards += 1 }
            _ = e.nextDay()
            let lw = try XCTUnwrap(e.state.companies.first).value("lastW")
            customers = max(customers, lw["D"].double)
            revenue = max(revenue, lw["rev"].double)
        }
        return (customers, revenue, cards)
    }

    func testAFreshCompanySellsInItsFirstTwoWeeks() throws {
        let cases: [(String, String, String?, SalesChannel?)] = [("bakery", "NO", "Oslo", .consumers), ("cleaning", "NO", "Oslo", .business), ("cafe", "UK", nil, nil), ("kiosk", "NO", "Oslo", nil), ("barber", "UK", nil, nil)]
        for (trade, country, city, channel) in cases {
            let r = try play(trade, country: country, city: city, channel: channel)
            let label = "\(trade) \(country) \(channel?.rawValue ?? "default")"
            XCTAssertGreaterThan(r.customers, 0, "\(label): no customers")
            XCTAssertGreaterThan(r.revenue, 0, "\(label): no sales")
            XCTAssertGreaterThan(r.cards, 0, "\(label): no day move card")
        }
    }
}
