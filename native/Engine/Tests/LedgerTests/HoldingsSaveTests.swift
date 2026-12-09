import XCTest
import GameCore

final class HoldingsSaveTests: XCTestCase {
    private func freshState() throws -> GameState {
        let url = try XCTUnwrap(Bundle.module.url(forResource: "save_cafe_week3", withExtension: "json", subdirectory: "Golden"))
        return try JSONDecoder().decode(GameState.self, from: Data(contentsOf: url))
    }

    func testFreshStateHoldsNothingAndWritesNoKey() throws {
        let state = try freshState()
        XCTAssertTrue(state.holdings.isEmpty)
        let written = try JSONDecoder().decode(JSONValue.self, from: JSONEncoder().encode(state))
        XCTAssertTrue(written[StateKey.holdings].isNull)
    }

    func testHoldingsSurviveSaveAndLoad() throws {
        var state = try freshState()
        let owner = state.playerOwner
        let plot = state.addHolding(.plot, owner: owner, detail: ["city": .string("Leeds")])
        let building = state.addHolding(.building, owner: owner, usedBy: 7)
        let contract = state.addHolding(.employmentContract, owner: .venture(3))
        let loaded = try JSONDecoder().decode(GameState.self, from: JSONEncoder().encode(state))
        XCTAssertEqual(loaded.holdings, state.holdings)
        XCTAssertEqual(loaded.holdings.record(plot)?.detail["city"], .string("Leeds"))
        XCTAssertEqual(loaded.holdings.record(building)?.usedBy, 7)
        XCTAssertEqual(loaded.holdings.record(contract)?.owner, .venture(3))
        XCTAssertEqual(Set([plot.id, building.id, contract.id]).count, 3)
    }

    func testPlayerNetWorthUsesCashAndLoans() throws {
        var state = try freshState()
        let ref = state.addHolding(.building, owner: state.playerOwner)
        state.addHolding(.vehicle, owner: .player("Someone else"))
        let loanBalance = state.loans.reduce(0) { $0 + $1.balance }
        let worth = state.playerNetWorth(valuation: { $0.ref == ref ? 1000 : 5000 }, otherDebts: 10)
        XCTAssertEqual(worth, 1000 + state.cash - loanBalance - 10, accuracy: 0.001)
    }
}
