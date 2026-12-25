import XCTest
@testable import Ledger

@MainActor
final class WhatsNewTests: XCTestCase {
    private func update(_ id: String, _ build: Int, _ priorities: [Int]) -> WhatsNewUpdate {
        WhatsNewUpdate(id: id, fromBuild: build, name: id, date: nil, features: priorities.enumerated().map { (i, p) in
            WhatsNewFeature(title: "\(id) \(i + 1)", text: "Text", painting: "moment.contract", priority: p, order: i + 1, focus: nil)
        })
    }

    private var two: [WhatsNewUpdate] { [update("old", 71, [1, 2, 3, 4, 5]), update("new", 72, [1, 2, 3])] }
    private var four: [WhatsNewUpdate] { two + [update("third", 75, [1, 4, 5]), update("fourth", 78, [2, 3, 6])] }

    private func titles(_ plan: WhatsNewPlan) -> [String] { plan.pages.map(\.feature.title) }

    func testBrandNewPlayerSeesNothingAndIsRecorded() {
        let plan = WhatsNewPlanner.plan(updates: two, current: 72, seen: nil, hasSave: false)
        XCTAssertEqual(plan, WhatsNewPlan(pages: [], record: 72))
    }

    func testNeverRecordedPlayerWithASaveLastSawBuild71() {
        let plan = WhatsNewPlanner.plan(updates: two, current: 72, seen: nil, hasSave: true)
        XCTAssertEqual(titles(plan), ["new 1", "new 2", "new 3"])
        XCTAssertEqual(plan.record, 72)
    }

    func testOneMissedUpdateShowsItsTopFeaturesOnly() {
        let updates = [update("a", 71, [1]), update("b", 72, [7, 2, 6, 1, 5, 3, 4])]
        let plan = WhatsNewPlanner.plan(updates: updates, current: 72, seen: 71, hasSave: true)
        XCTAssertEqual(titles(plan), ["b 2", "b 4", "b 5", "b 6", "b 7"])
        XCTAssertEqual(Set(plan.pages.map(\.label)), ["New today"])
    }

    func testSeveralMissedShowAtMostFiveBestNewestFirst() {
        let plan = WhatsNewPlanner.plan(updates: four, current: 80, seen: 70, hasSave: true)
        XCTAssertEqual(titles(plan), ["fourth 1", "third 1", "new 1", "new 2", "old 1"])
        XCTAssertEqual(plan.pages.map(\.label),
                       ["New today", "From the update before", "Also new since you last played", "Also new since you last played", "Also new since you last played"])
        XCTAssertEqual(plan.record, 80)
    }

    func testAnyBuildAboveTheEntryShowsIt() {
        XCTAssertEqual(WhatsNewPlanner.plan(updates: two, current: 90, seen: 71, hasSave: true).pages.count, 3)
    }

    func testAnUpdateNewerThanThisBuildIsNotShown() {
        let plan = WhatsNewPlanner.plan(updates: four, current: 72, seen: 71, hasSave: true)
        XCTAssertEqual(Set(plan.pages.map(\.updateID)), ["new"])
    }

    func testSameVersionShowsNothing() {
        XCTAssertEqual(WhatsNewPlanner.plan(updates: two, current: 72, seen: 72, hasSave: true), WhatsNewPlan(pages: [], record: nil))
    }

    func testDowngradeShowsNothingAndKeepsTheHigherBuild() {
        XCTAssertEqual(WhatsNewPlanner.plan(updates: four, current: 72, seen: 78, hasSave: true), WhatsNewPlan(pages: [], record: nil))
    }

    func testUpdateWithNoEntryIsRecorded() {
        XCTAssertEqual(WhatsNewPlanner.plan(updates: two, current: 74, seen: 73, hasSave: true), WhatsNewPlan(pages: [], record: 74))
    }

    func testShownOnce() {
        let name = "whats-new-tests"
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        defer { defaults.removePersistentDomain(forName: name) }
        let first = WhatsNewCenter(defaults: defaults)
        first.prepare(updates: two, current: 72, hasSave: true)
        XCTAssertTrue(first.waiting)
        XCTAssertNil(first.seenBuild)
        first.present()
        XCTAssertTrue(first.isShown)
        XCTAssertEqual(first.seenBuild, 72)
        first.dismiss()
        XCTAssertFalse(first.isShown)
        let second = WhatsNewCenter(defaults: defaults)
        second.prepare(updates: two, current: 72, hasSave: true)
        XCTAssertFalse(second.waiting)
    }

    func testTheShippedFileHasTheNextBuildAndItsPaintings() throws {
        let updates = WhatsNewCatalog.updates
        XCTAssertEqual(updates.map(\.fromBuild), [75, 74, 73, 72, 71])
        for feature in updates.flatMap(\.features) {
            XCTAssertNotNil(ArtAsset.source(feature.painting), feature.painting)
        }
        XCTAssertEqual(WhatsNewPlanner.plan(updates: updates, current: 74, seen: nil, hasSave: true).pages.count, 5)
    }

    func testAutomatedRunsNeverShowItOnTheirOwn() {
        XCTAssertTrue(TestHooks.shared.automated)
    }
}
