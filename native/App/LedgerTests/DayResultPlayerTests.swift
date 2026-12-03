import XCTest
import Countries
import Simulation
@testable import Ledger

@MainActor
final class DayResultPlayerTests: XCTestCase {
    private func brief(_ drop: DayDrop?, effect: DayEffect? = nil) -> DayResultBrief {
        DayResultBrief(customers: 24, cash: 1_250, currency: MBSample.currency, effect: effect, drop: drop)
    }

    private let offer = DayEventOffer(title: "Bulk order", line: "A buyer wants forty units.", takeLabel: "Take", skipLabel: "Skip")

    func testBeginShowsTheCardAtOnce() {
        let player = DayResultPlayer()
        player.begin(day: 3)
        XCTAssertTrue(player.isActive)
        XCTAssertEqual(player.stage, .waiting)
        XCTAssertEqual(player.day, 3)
    }

    func testPlainDayClosesItself() async {
        let player = DayResultPlayer()
        player.begin(day: 2)
        let effect = DayEffect(title: "Price cut", line: "Price cut: +18 customers", customers: 18, good: true)
        await player.play(brief(nil, effect: effect), reduced: true)
        XCTAssertFalse(player.isActive)
    }

    func testBoxDropClimbsToItsRarityAndCloses() async {
        let player = DayResultPlayer()
        player.begin(day: 2)
        await player.play(brief(DayDrop(id: "a", kind: .box(.epic))), reduced: true)
        XCTAssertFalse(player.isActive)
    }

    func testEventOfferWaitsForTheAnswer() async {
        let player = DayResultPlayer()
        player.begin(day: 2)
        await player.play(brief(DayDrop(id: "b", kind: .event(offer))), reduced: true)
        XCTAssertEqual(player.offer?.id, "b")
        player.close()
        XCTAssertFalse(player.isActive)
    }

    func testSkipKeepsAnOpenOffer() async {
        let player = DayResultPlayer()
        player.begin(day: 2)
        let task = Task { @MainActor in await player.play(brief(DayDrop(id: "b", kind: .event(offer))), reduced: false) }
        try? await Task.sleep(nanoseconds: 100_000_000)
        player.skip()
        await task.value
        XCTAssertEqual(player.offer?.id, "b")
        XCTAssertEqual(player.customers, 24)
    }

    func testSkipClosesAPlainDay() async {
        let player = DayResultPlayer()
        player.begin(day: 2)
        let task = Task { @MainActor in await player.play(brief(DayDrop(id: "c", kind: .gold(5))), reduced: false) }
        try? await Task.sleep(nanoseconds: 100_000_000)
        player.skip()
        await task.value
        XCTAssertFalse(player.isActive)
    }
}
