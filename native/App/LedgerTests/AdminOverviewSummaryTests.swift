import XCTest
@testable import Ledger

@MainActor
final class AdminOverviewSummaryTests: XCTestCase {
    func testEverySectionIsReachableFromTheOverviewOnce() {
        let listed: [AdminApp.Section] = AdminGroup.allCases.flatMap { $0.sections }
        XCTAssertEqual(listed.count, Set(listed).count)
        XCTAssertEqual(Set(listed), Set(AdminApp.Section.allCases).subtracting([.overview]))
    }

    func testNothingIsInventedBeforeTheServerAnswers() {
        let s = AdminOverviewSummary.make(launch: nil, waiting: 0, computers: nil, crashes: [], gifts: [], events: nil)
        XCTAssertEqual(s.status, "Not loaded")
        XCTAssertNil(s.minBuild)
        XCTAssertEqual(s.computers, "\u{2013}")
        XCTAssertEqual(s.eventNow, "\u{2013}")
    }

    func testOverviewAddsUpWhatTheServerSent() {
        func gift(_ id: String, uses: Int, redeemed: Int, expired: Bool) -> AdminGift {
            AdminGift(id: id, note: "", hint: nil, gold: 1, items: [], boxes: [:], uses: uses, used: redeemed, redeemed: redeemed,
                      expiresAt: nil, expired: expired, createdAt: 0, by: "")
        }
        let launch = LaunchConfig(minBuild: 70, maintenance: true, message: "", storeUrl: "")
        let computers = AdminComputerPlayers(count: 10, paused: 3, players: [])
        let crashes = [CrashBuild(build: 70, version: "1.0", count: 2, lastAt: 0, signatures: []),
                       CrashBuild(build: 71, version: "1.0", count: 5, lastAt: 0, signatures: [])]
        let gifts = [gift("a", uses: 2, redeemed: 1, expired: false), gift("b", uses: 1, redeemed: 1, expired: false),
                     gift("c", uses: 5, redeemed: 0, expired: true)]
        let s = AdminOverviewSummary.make(launch: launch, waiting: 4, computers: computers, crashes: crashes, gifts: gifts, events: nil)
        XCTAssertEqual(s.status, "Maintenance on")
        XCTAssertEqual(s.minBuild, 70)
        XCTAssertEqual(s.waitingChanges, 4)
        XCTAssertEqual(s.computers, "7 of 10")
        XCTAssertEqual(s.crashReports, 7)
        XCTAssertEqual(s.openGiftCodes, 1)
    }
}
