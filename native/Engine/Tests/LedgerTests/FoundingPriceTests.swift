import XCTest
import GameCore
import Countries
import Finance
@testable import Simulation

final class FoundingPriceTests: XCTestCase {
    func testTheFirstPriceAddsUpFromTheCardToTheSigning() throws {
        let e = try GameEngine.newTestGame(countryCode: "FR", playerName: "T", seed: 9, story: .fresh, tutorial: true)
        let city: String = e.state.player.cityID
        for trade in ["cafe", "bakery", "conv"] {
            guard let size = e.openingSize(tradeID: trade, cityID: city),
                  let plan = e.newCompanyPlan(tradeID: trade, cityID: city, size: size), let quote = plan.firstRun else { continue }
            let card: Double = try XCTUnwrap(e.openingPrice(tradeID: trade, cityID: city))
            XCTAssertEqual(card, plan.price, accuracy: 0.5, trade)
            XCTAssertEqual(plan.price, quote.loan + quote.grant + quote.paidFromSavings, accuracy: 0.5, trade)
            print("PRICE", trade, "card", card, "loan", quote.loan, "grant", quote.grant, "own", quote.paidFromSavings,
                  "old card", e.tradePickerRows().first { $0.tradeID == trade }?.startUpCost ?? 0)
        }
    }

    func testTheCardPriceIsWhatTheFoundingReallyCosts() throws {
        for country in ["FR", "UK", "NO"] {
            var e = try GameEngine.newTestGame(countryCode: country, playerName: "T", seed: 9, story: .fresh, tutorial: true)
            let city: String = e.state.player.cityID
            let card: Double = try XCTUnwrap(e.openingPrice(tradeID: "cafe", cityID: city))
            let before: Double = Payments.liquid(e.state)
            guard case .success = e.startCompanyChoosingPremises(tradeID: "cafe", cityID: city, size: e.openingSize(tradeID: "cafe", cityID: city), name: "Test Cafe", pick: nil) else {
                return XCTFail("\(country): cafe was not founded")
            }
            let spent: Double = before - Payments.liquid(e.state) + OpeningLoan.amount(e.state) + StartGrant.amount(e.state)
            XCTAssertEqual(card, spent, accuracy: 2, country)
        }
    }

    func testALaterFoundingCardShowsTheSigningTotal() throws {
        let e = try GameEngine.newTestGame(countryCode: "UK", playerName: "T", seed: 9, story: .loan)
        let city: String = e.state.player.cityID
        let started = Date()
        var priced = 0
        for row in e.tradePickerRows() where row.blocked == nil && row.startUpCost != nil {
            guard let size = e.openingSize(tradeID: row.tradeID, cityID: city),
                  let plan = e.newCompanyPlan(tradeID: row.tradeID, cityID: city, size: size) else { continue }
            XCTAssertEqual(try XCTUnwrap(e.openingPrice(tradeID: row.tradeID, cityID: city)), plan.price, accuracy: 0.5, row.tradeID)
            XCTAssertEqual(plan.price, plan.lines.reduce(0) { $0 + $1.amount } + plan.estimate.shareCapital, accuracy: 0.5, row.tradeID)
            priced += 1
        }
        print("PERF openingPrice for", priced, "trades", Date().timeIntervalSince(started))
        XCTAssertGreaterThan(priced, 3)
    }
}
