import XCTest
@testable import Ledger

final class MBFeelTests: XCTestCase {
    func testEveryFeelBuildsAPattern() {
        let sizes: [MBMoneySize] = [.s, .m, .l, .xl]
        var feels: [MBFeel] = [
            .tick, .select, .press, .pressMain, .holdClimb, .holdLand, .holdCancel,
            .detent, .step, .open, .close, .refuse,
            .dayTurn, .bigPayment, .cashLow, .cardLand, .outcomeGood, .outcomeBad,
            .personJoin, .personLeave, .sealThud, .dealLost, .momentRise, .figureLand,
            .alarm, .powerDown, .rewardRise, .stamp, .crack, .gavel, .rumble, .bell,
        ]
        feels += sizes.map { MBFeel.moneyIn($0) }
        feels += sizes.map { MBFeel.moneyOut($0) }
        feels += MBRarity.allCases.map { MBFeel.boxBurst($0) }
        for feel in feels {
            XCTAssertNoThrow(try feel.pattern(), "\(feel)")
        }
    }

    func testHoldClimbScalesWithDuration() throws {
        let short = try MBFeel.holdClimb.pattern(holdDuration: 0.55).duration
        let full = try MBFeel.holdClimb.pattern().duration
        XCTAssertLessThan(short, full)
    }

    func testMoneySizeBands() {
        XCTAssertNil(MBMoneySize.of(change: 0.5, netWorthBefore: 10_000))
        XCTAssertEqual(MBMoneySize.of(change: 5, netWorthBefore: 10_000), .s)
        XCTAssertEqual(MBMoneySize.of(change: 50, netWorthBefore: 10_000), .m)
        XCTAssertEqual(MBMoneySize.of(change: 200, netWorthBefore: 10_000), .l)
        XCTAssertEqual(MBMoneySize.of(change: 600, netWorthBefore: 10_000), .xl)
    }

    func testPriorityOrder() {
        XCTAssertGreaterThan(MBFeel.alarm.priority, MBFeel.powerDown.priority)
        XCTAssertGreaterThan(MBFeel.tick.priority, MBFeel.holdCancel.priority)
        XCTAssertGreaterThan(MBFeel.holdClimb.priority, MBFeel.holdCancel.priority)
    }
}
