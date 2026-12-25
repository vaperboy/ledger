import XCTest
import GameCore
import Property
@testable import Simulation

final class PlotPageReadsTests: XCTestCase {
    func testCreamFromSevenToSevenInTheEveningAndDarkAtNight() {
        for hour in 0..<24 {
            XCTAssertEqual(DayLight.isDay(hour: hour), hour >= 7 && hour < 19, "\(hour)")
        }
        XCTAssertFalse(DayLight.isDay(hour: 6))
        XCTAssertTrue(DayLight.isDay(hour: 7))
        XCTAssertTrue(DayLight.isDay(hour: 18))
        XCTAssertFalse(DayLight.isDay(hour: 19))
    }

    func testWhatYouPaidIsNotSaidWhileThePlotIsStillBeingPaidOff() throws {
        var e = try BuildTestSupport.engine(cash: 20_000_000_000)
        let id = try e.signPlotContract(cityID: BuildTestSupport.cityID(e), district: "Riverside", intendedKind: .house).get()
        let ref = try XCTUnwrap(e.state.paymentContract(id)?.assets.first)
        XCTAssertNil(e.plotPaid(ref))
        let total = try XCTUnwrap(e.state.paymentContract(id)?.contractPrice)
        _ = try e.payContractInFull(id).get()
        XCTAssertEqual(try XCTUnwrap(e.plotPaid(ref)), total, accuracy: 0.5)
    }
}
