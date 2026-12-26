import XCTest
import GameCore
import Businesses
import SaveSystem
import Simulation

final class NothingOnSaleTests: XCTestCase {
    private func founded(_ trade: String) throws -> (GameEngine, Int) {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "Tester", seed: 21)
        e.update { s, _, _ in s.cash = 40_000_000 }
        guard case .success(let out) = e.startCompanyChoosingPremises(tradeID: trade, cityID: e.state.player.cityID, size: 1, name: nil, pick: nil) else { throw SetupFailure("not started") }
        return (e, out.companyID)
    }

    func testANewCompanyHasNothingOnSaleInAnyTradeThatListsThings() throws {
        for trade in ["cafe", "barber", "grocery", "cons", "restaurant"] {
            let (e, id) = try founded(trade)
            XCTAssertTrue(e.salesItems(companyID: id).isEmpty, "\(trade): \(e.salesItems(companyID: id).map(\.name))")
            XCTAssertFalse(e.salesItemChoices(companyID: id).isEmpty, trade)
        }
    }

    func testWithNothingPickedItNeverSells() throws {
        var (e, id) = try founded("cafe")
        for _ in 0..<(7 * 12) { e.nextDay() }
        let books = try XCTUnwrap(e.state.company(id)).activity.total
        XCTAssertEqual(books["rev"] ?? 0, 0, accuracy: 0.01)
    }

    func testPickingOneThingPutsOnlyThatOnSale() throws {
        var (e, id) = try founded("cafe")
        let choices = e.salesItemChoices(companyID: id)
        let second = try XCTUnwrap(choices.dropFirst().first)
        XCTAssertEqual(e.setItemOffered(companyID: id, itemID: choices[0].id, on: true), .applied)
        XCTAssertEqual(e.salesItems(companyID: id).map(\.id), [choices[0].id])
        XCTAssertEqual(e.setItemOffered(companyID: id, itemID: choices[0].id, on: false), .applied)
        XCTAssertTrue(e.salesItems(companyID: id).isEmpty, "the first item is not forced back on")
        XCTAssertNotNil(second)
    }

    func testAnOlderCompanyKeepsSellingItsFirstThing() throws {
        var (e, id) = try founded("cafe")
        e.update { s, _, _ in
            guard let i = s.companyIndex(id) else { return }
            var pick = s.companies[i].value("pick1")
            pick["bare"] = .null
            s.companies[i].set("pick1", pick)
        }
        XCTAssertEqual(e.salesItems(companyID: id).count, 1)
    }

    func testTheTutorialWaitsForAPickBeforeThePriceStep() throws {
        var (e, id) = try founded("cafe")
        e.update { s, _, _ in
            s.companies[s.companyIndex(id)!].status = .open
            s.rest[Tutorial.key] = .object(["step": .string(TutorialStep.pickProduct.rawValue)])
        }
        e.settleTutorial()
        XCTAssertEqual(e.tutorialStep, .pickProduct)
        e.nextDay()
        XCTAssertEqual(e.tutorialStep, .pickProduct)
        let first = try XCTUnwrap(e.salesItemChoices(companyID: id).first)
        XCTAssertEqual(e.setItemOffered(companyID: id, itemID: first.id, on: true), .applied)
        XCTAssertEqual(e.tutorialStep, .setPrice)
    }

    func testAPickSurvivesTheFirstWeeksInEveryStarterTrade() throws {
        for trade in GameEngine.startableTrades(countryCode: "UK").map(\.id) {
            var (e, id) = try founded(trade)
            guard e.salesItems(companyID: id).isEmpty, let first = e.salesItemChoices(companyID: id).first else { continue }
            XCTAssertEqual(e.setItemOffered(companyID: id, itemID: first.id, on: true), .applied, trade)
            for _ in 0..<15 { e.nextDay() }
            XCTAssertFalse(e.salesItems(companyID: id).isEmpty, "\(trade) lost the pick")
        }
    }
}
