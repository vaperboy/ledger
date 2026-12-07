import XCTest
import Countries
import Simulation
@testable import Ledger

@MainActor
final class DayResultPlayerTests: XCTestCase {
    private func brief(_ drops: [DayDrop], effect: DayEffect? = nil) -> DayResultBrief {
        DayResultBrief(key: "save.1.3", day: 3, dateText: "8 Oct", customers: 24, profit: 1_250, currency: MBSample.currency, effect: effect, drops: drops)
    }

    private let offer = DayOffer(kind: .bulkOrder, companyID: 1, title: "Bulk order", detail: "A buyer wants forty units.", revenue: 400, cost: 160)

    func testBeginShowsTheCardAtOnceWithoutZeroFigures() {
        let player = DayResultPlayer()
        player.begin()
        XCTAssertTrue(player.isActive)
        XCTAssertEqual(player.stage, .waiting)
        XCTAssertFalse(player.hasFigures)
    }

    func testTheNextDayKeepsTheLastFiguresUntilNewOnesArrive() async {
        let player = DayResultPlayer()
        player.begin()
        await player.play(brief([]), reduced: true)
        XCTAssertFalse(player.isActive)
        XCTAssertTrue(player.hasResult)
        XCTAssertEqual(player.customers, 24)
        XCTAssertEqual(player.profit, 1_250)
        player.begin()
        XCTAssertTrue(player.hasFigures)
        XCTAssertEqual(player.customers, 24)
        XCTAssertEqual(player.profit, 1_250)
        XCTAssertEqual(player.day, 3)
    }

    func testPlainDayClosesItself() async {
        let player = DayResultPlayer()
        player.begin()
        let effect = DayEffect(companyID: 1, company: "Corner Shop", move: "Price cut", by: "", customers: 18, money: 12, soldOutAvoided: false,
                               line: "Price cut: +18 customers")
        await player.play(brief([], effect: effect), reduced: true)
        XCTAssertFalse(player.isActive)
    }

    func testTheResultPlaysThreeSecondsAndNamesTheMove() async {
        let player = DayResultPlayer()
        player.begin()
        let effect = DayEffect(companyID: 1, company: "Corner Shop", move: "Price cut", by: "", customers: 18, money: 12, soldOutAvoided: false,
                               line: "Price cut: +18 customers, +12")
        let b = brief([], effect: effect)
        XCTAssertEqual(b.headline, "Price cut")
        let started = Date()
        await player.play(b, reduced: true)
        XCTAssertGreaterThanOrEqual(Date().timeIntervalSince(started), DayResultTiming.total * 0.95 * TestHooks.shared.slow)
        XCTAssertFalse(player.isActive)
    }

    func testBoxDropClimbsToItsRarityAndCloses() async {
        let player = DayResultPlayer()
        player.begin()
        await player.play(brief([.box(.grand)]), reduced: true)
        XCTAssertFalse(player.isActive)
    }

    func testEventOfferWaitsForTheAnswer() async {
        let player = DayResultPlayer()
        player.begin()
        await player.play(brief([.gold(5, jackpot: false), .offer(offer)]), reduced: true)
        XCTAssertEqual(player.offer, offer)
        player.close()
        XCTAssertFalse(player.isActive)
    }

    func testSkipKeepsAnOpenOffer() async {
        let player = DayResultPlayer()
        player.begin()
        let task = Task { @MainActor in await player.play(brief([.gold(5, jackpot: false), .offer(offer)]), reduced: false) }
        try? await Task.sleep(nanoseconds: 100_000_000)
        player.skip()
        await task.value
        XCTAssertEqual(player.offer, offer)
        XCTAssertEqual(player.customers, 24)
    }

    func testSkipClosesAPlainDay() async {
        let player = DayResultPlayer()
        player.begin()
        let task = Task { @MainActor in await player.play(brief([.gold(5, jackpot: false)]), reduced: false) }
        try? await Task.sleep(nanoseconds: 100_000_000)
        player.skip()
        await task.value
        XCTAssertFalse(player.isActive)
    }

    func testBadEffectTurnsTheManagerWorried() async {
        let player = DayResultPlayer()
        player.begin()
        let effect = DayEffect(companyID: 1, company: "Corner Shop", move: "Price rise", by: "", customers: -6, money: -14, soldOutAvoided: false,
                               line: "Price rise: \u{2212}6 customers")
        let task = Task { @MainActor in await player.play(brief([.offer(offer)], effect: effect), reduced: false) }
        try? await Task.sleep(nanoseconds: 100_000_000)
        player.skip()
        await task.value
        XCTAssertEqual(player.mood, .worried)
    }
}
