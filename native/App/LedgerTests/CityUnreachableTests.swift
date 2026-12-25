import XCTest
import GameCore
import Finance
import Simulation
@testable import Ledger

@MainActor
final class CityUnreachableTests: XCTestCase {
    private let choice = CityPlaceChoice(placeID: "UK.nowhere.1", countryCode: "UK", cityID: "nowhere", address: "1 Test Row", monthlyRent: 100, price: 1_000)

    override func tearDown() {
        AccountGate.shared.cityIsShared = { false }
        super.tearDown()
    }

    private func makeStore() async -> GameStore {
        let store = GameStore()
        _ = await store.newGame(name: "City", countryCode: "UK")
        store.act { (e: inout GameEngine) in
            e.update { s, _, _ in Payments.playerReceives(&s, 1_000_000, label: "Test funds") }
        }
        return store
    }

    func testASignedInPlayerCannotDealWhenTheTownCannotBeRead() async throws {
        let store = await makeStore()
        AccountGate.shared.cityIsShared = { true }
        let before = try XCTUnwrap(store.engine).state.cash
        let outcome = await store.cityDeal(.buy, at: choice, online: nil)
        XCTAssertEqual(outcome, .refused("The city can't be reached right now. Try again."))
        XCTAssertEqual(store.engine?.state.cash, before)
    }

    func testAGuestKeepsDealingOnThePhone() async throws {
        let store = await makeStore()
        AccountGate.shared.cityIsShared = { false }
        let outcome = await store.cityDeal(.buy, at: choice, online: nil)
        XCTAssertNotEqual(outcome, .refused(CityWords.unreachable))
    }
}
