import XCTest
import GameCore
import OnlineLogic
@testable import Businesses
@testable import Simulation

final class CheatMachineModelTests: XCTestCase {
    func testTheAccountSyncSaysWhichModelAHeldMachineIs() throws {
        var e = try MoneyLoop.rich(seed: 64, country: "NO")
        e.receiveMarketMachine(tradeID: "t-1", model: "eq.bakery.oven", kind: "equipment", serverID: 9_001, ageYears: 2, price: 1_000)
        let snapshot = try XCTUnwrap(e.accountSnapshot())
        XCTAssertEqual(snapshot.holdings.first { $0.id == 9_001 }?.model, "eq.bakery.oven")
        let row = try XCTUnwrap(AccountSyncWire.holdings(snapshot).first { $0["id"] == .number(9_001) })
        XCTAssertEqual(row["model"], .string("eq.bakery.oven"))
    }
}
