import XCTest
import Simulation
@testable import Ledger

@MainActor
final class BoxOpeningSequenceTests: XCTestCase {
    func testDearerBoxesBuildUpLongerBeforeTheReveal() {
        let prices: [Int] = [0, 25, 75, 110, 200, 260]
        let totals: [Double] = prices.map { (p: Int) -> Double in
            let plan = BoxFilmPlan(price: p, lid: 2.0)
            return plan.lead + plan.filmLead
        }
        for i in 1..<totals.count { XCTAssertGreaterThanOrEqual(totals[i], totals[i - 1]) }
        XCTAssertGreaterThan(totals[4], totals[0] + 0.8)
    }

    func testBuildUpLeadsAreInTheSlowPremiumRange() {
        XCTAssertGreaterThanOrEqual(BoxFilmPlan(price: 0, lid: 1).lead, 0.6)
        XCTAssertLessThanOrEqual(BoxFilmPlan(price: 500, lid: 1).lead, 1.4)
    }

    func testCinemaBurstFollowsTheFilmLeadSoRevealWaitsForTheLid() {
        let c = BoxCinema(rarity: .rare, filmLead: 1.7)
        XCTAssertEqual(c.burstAt, 1.7, accuracy: 0.0001)
        XCTAssertGreaterThan(c.landAt, c.burstAt + 1.2)
    }

    func testEveryOpeningClipHasAProfileAndAStillPicture() {
        for kind in BoxKind.allCases {
            guard BoxOpenFilmFile.url(kind) != nil else { continue }
            XCTAssertNotNil(BoxOpenFilmFile.still(kind), kind.rawValue)
            XCTAssertNotNil(BoxFilmProfile.of(BoxPicture.name(kind)), kind.rawValue)
        }
    }

    func testSmokeColourFollowsTheBestRarity() {
        let rarities: [BoxRarity] = [.common, .rare, .epic, .legendary]
        let colours: [String] = rarities.map { (r: BoxRarity) -> String in String(describing: BoxFilmGrade.tint(r).vivid) }
        XCTAssertEqual(Set(colours).count, 4)
        XCTAssertEqual(BoxFilmGrade.tint(.epic), MBRarity.epic)
    }

    func testCountUpShowsOneCleanNumber() {
        for t in stride(from: 0.0, through: 1.0, by: 0.05) { XCTAssertEqual(BoxCountUp.shown(1, elapsed: t), 1) }
        var last: Int = -1
        for t in stride(from: 0.0, through: 1.0, by: 0.05) {
            let v = BoxCountUp.shown(250, elapsed: t)
            XCTAssertGreaterThanOrEqual(v, last)
            last = v
        }
        XCTAssertEqual(last, 250)
    }

    func testWaitingShakeCalmsBeforeTheFilmTakesOver() {
        let busy = BoxCinema.waiting(0.8, reduced: false, lead: 0.8, calming: 0)
        let calm = BoxCinema.waiting(0.8, reduced: false, lead: 0.8, calming: 1)
        XCTAssertEqual(calm.tilt, 0, accuracy: 0.0001)
        XCTAssertEqual(calm.hop, 0, accuracy: 0.0001)
        XCTAssertNotEqual(busy.tilt, 0)
    }

    func testRevealClockWaitsForTheFilmSoTheBurstMatchesTheLid() {
        let model = BoxStageModel(request: .open(.free, count: 1))
        model.reveal([BoxResult(rarity: .rare, content: .gold(2, doubled: false), guaranteed: false)], completed: [])
        XCTAssertEqual(model.phase, .reveal)
        XCTAssertTrue(model.filming)
        XCTAssertNil(model.revealStart)
        model.cancelAll()
    }

    func testHeaderStaysHiddenUntilTheResultIsShown() {
        let model = BoxStageModel(request: .open(.free, count: 1))
        XCTAssertEqual(model.phase, .waiting)
        XCTAssertFalse(model.showsHeader)
    }
}
