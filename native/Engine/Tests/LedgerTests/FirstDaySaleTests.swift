import XCTest
import GameCore
import Countries
@testable import Businesses
import Simulation

final class FirstDaySaleTests: XCTestCase {
    private let countries = ["UK", "NO", "US"]
    private let everydayTrades = ["cafe", "bakery", "kiosk", "boutique", "foodtruck", "cleaning"]

    private func founded(_ country: String, _ trade: String) throws -> GameEngine {
        var e = try GameEngine.newTestGame(countryCode: country, playerName: "Tester", seed: 3, story: .fresh, tutorial: true)
        let city = e.state.player.cityID
        guard case .success(let out) = e.startCompanyChoosingPremises(tradeID: trade, cityID: city, size: e.affordableStartSize(tradeID: trade, cityID: city), name: nil, pick: nil) else {
            XCTFail("\(country) \(trade) could not be founded")
            return e
        }
        if e.salesItems(companyID: out.companyID).isEmpty, let first = e.salesItemChoices(companyID: out.companyID).first {
            XCTAssertEqual(e.setItemOffered(companyID: out.companyID, itemID: first.id, on: true), .applied, "\(country) \(trade)")
        }
        XCTAssertFalse(FirstSale.happened(e.state), "\(country) \(trade)")
        return e
    }

    func testEverydayTradesSellOnTheFirstDayWithDefaultChoices() throws {
        for country in countries {
            for trade in everydayTrades {
                var e = try founded(country, trade)
                e.nextDay()
                XCTAssertTrue(FirstSale.happened(e.state), "\(country) \(trade)")
                XCTAssertGreaterThan(e.largestPaymentToday(companyID: nil)?.amount ?? 0, 0, "\(country) \(trade)")
            }
        }
    }

    func testEveryStarterTradeMakesItsFirstSaleInTheFirstWeek() throws {
        for country in countries {
            for trade in GameEngine.startableTrades(countryCode: country).map({ $0.id }) {
                var e = try founded(country, trade)
                for _ in 0..<7 where !FirstSale.happened(e.state) { e.nextDay() }
                XCTAssertTrue(FirstSale.happened(e.state), "\(country) \(trade)")
            }
        }
    }
}
