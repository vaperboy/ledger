import XCTest
import GameCore
import Simulation

final class PayOutlookTests: XCTestCase {
    private func engine(cash: Double) throws -> GameEngine {
        var e = try GameEngine.newGame(countryCode: "NO", playerName: "Tester", seed: 3)
        e.update { s, _, _ in s.cash = cash }
        return e
    }

    func testItSaysHowManyDaysTheMoneyLastsWhenThePaymentsRunOutFirst() throws {
        let outlook = try engine(cash: 1_000).payOutlook(dueNow: 100, newDaily: 100, newOwed: 100_000, days: 130)
        XCTAssertEqual(outlook.daysLasting, 9)
        XCTAssertEqual(outlook.daily, 100)
    }

    func testMoneyThatCoversEveryPaymentUntilTheBuildingIsReadyRaisesNoWarning() throws {
        XCTAssertNil(try engine(cash: 1_000).payOutlook(dueNow: 0, newDaily: 100, newOwed: 500, days: 130).daysLasting)
    }

    func testThePaymentsAlreadyRunningCountToo() throws {
        var e = try engine(cash: 500_000_000)
        _ = try e.signPlotContract(cityID: e.state.player.cityID, district: "Outskirts", intendedKind: .house).get()
        let running = try XCTUnwrap(e.state.paymentContracts.first).dailyPayment
        XCTAssertEqual(e.payOutlook(dueNow: 0, newDaily: 50, newOwed: 100, days: 1).daily, running + 50)
    }
}
