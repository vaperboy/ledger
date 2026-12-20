import XCTest
import GameCore
import Businesses
@testable import Simulation

final class PlayerMarketRentSettlementsTests: XCTestCase {
    private func engine() throws -> GameEngine {
        var e = try ScenarioTests.engine("NO", seed: 21)
        _ = ScenarioTests.start(&e, "cafe", name: "Rent Cafe")
        return e
    }

    func testRentReceivedFromTheServerAddsMoneyOnceWithPlainWords() throws {
        var e = try engine()
        let cash = e.state.cash
        let rate = OnlineSettlements.rate("NOK", e.state, e.data)
        let item = OnlineSettlement(id: "r-1", amount: 2000, currency: "NOK", kind: "pm_rent", label: "Rent received: 2,000 kr.",
                                    meta: .object(["title": .string("Rent received"), "tone": .string("good")]))
        XCTAssertEqual(e.bookOnlineSettlements([item]), ["r-1"])
        XCTAssertEqual(e.state.cash, cash + 2000 * rate, accuracy: 0.01)
        e.bookOnlineSettlements([item])
        XCTAssertEqual(e.state.cash, cash + 2000 * rate, accuracy: 0.01)
        XCTAssertTrue(e.state.messages.contains { $0.title == "Rent received" && $0.body == "Rent received: 2,000 kr." })
    }

    func testRentPaidFromTheServerTakesMoneyOnce() throws {
        var e = try engine()
        let cash = e.state.cash
        let rate = OnlineSettlements.rate("NOK", e.state, e.data)
        let item = OnlineSettlement(id: "r-2", amount: -1500, currency: "NOK", kind: "pm_rent_paid", label: "Rent paid: 1,500 kr.",
                                    meta: .object(["title": .string("Rent paid")]))
        e.bookOnlineSettlements([item])
        e.bookOnlineSettlements([item])
        XCTAssertEqual(e.state.cash, cash - 1500 * rate, accuracy: 0.01)
        XCTAssertTrue(e.state.messages.contains { $0.title == "Rent paid" })
    }

    func testMissedRentNoteMovesNoMoneyAndTellsThePlayer() throws {
        var e = try engine()
        let cash = e.state.cash
        let item = OnlineSettlement(id: "r-3", amount: 0, currency: "NOK", kind: "pm_rent_short", label: "Rent was not paid in full. You owe 500 kr.",
                                    meta: .object(["title": .string("Rent owed"), "tone": .string("bad")]))
        XCTAssertEqual(e.bookOnlineSettlements([item]), ["r-3"])
        XCTAssertEqual(e.state.cash, cash)
        XCTAssertTrue(e.state.messages.contains { $0.title == "Rent owed" })
    }
}
