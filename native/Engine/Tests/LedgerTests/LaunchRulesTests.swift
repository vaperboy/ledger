import XCTest
import OnlineLogic

final class LaunchRulesTests: XCTestCase {
    private func evidence(first: Bool = true, failed: Int = 2, path: Bool = false, request: Bool = true, since: Double = 10) -> OfflineEvidence {
        OfflineEvidence(firstProbeFinished: first, failedProbes: failed, pathSatisfied: path, requestFailed: request, secondsSinceActive: since)
    }

    func testOfflineConfirmedWhenEverythingAgrees() {
        XCTAssertTrue(OfflineVerdict.confirmed(evidence()))
    }

    func testNotConfirmedBeforeFirstProbeFinishes() {
        XCTAssertFalse(OfflineVerdict.confirmed(evidence(first: false)))
    }

    func testNotConfirmedInFirstSecondsAfterLaunch() {
        XCTAssertFalse(OfflineVerdict.confirmed(evidence(since: 1)))
    }

    func testOneFailedProbeIsNotEnough() {
        XCTAssertFalse(OfflineVerdict.confirmed(evidence(failed: 1)))
    }

    func testSatisfiedPathWithoutFailedRequestIsNotOffline() {
        XCTAssertFalse(OfflineVerdict.confirmed(evidence(path: true, request: false)))
    }

    func testSatisfiedPathWithFailedRequestIsOffline() {
        XCTAssertTrue(OfflineVerdict.confirmed(evidence(path: true, request: true)))
    }

    func testUnsatisfiedPathCountsWithoutFailedRequest() {
        XCTAssertTrue(OfflineVerdict.confirmed(evidence(path: false, request: false)))
    }

    func testProbeTimeoutIsLongEnough() {
        XCTAssertGreaterThanOrEqual(OfflineVerdict.probeTimeout, 8)
    }

    func testWelcomeBackShowsAfterThreeMinutes() {
        XCTAssertTrue(WelcomeBackRule.shouldShow(leftAt: 1_000, now: 1_180))
        XCTAssertTrue(WelcomeBackRule.shouldShow(leftAt: 1_000, now: 90_000))
    }

    func testWelcomeBackHiddenForShortBreaks() {
        XCTAssertFalse(WelcomeBackRule.shouldShow(leftAt: 1_000, now: 1_179))
    }

    func testWelcomeBackHiddenWithoutLeaveTimeOrWithClockGoingBack() {
        XCTAssertFalse(WelcomeBackRule.shouldShow(leftAt: 0, now: 99_999))
        XCTAssertFalse(WelcomeBackRule.shouldShow(leftAt: 5_000, now: 4_000))
    }

    func testLoadingProgressAdvancesAndFinishes() {
        let a = LoadingProgress.fraction(saveLoaded: false, engineReady: false, onlineReady: false, homeReady: false)
        let b = LoadingProgress.fraction(saveLoaded: true, engineReady: false, onlineReady: false, homeReady: false)
        let c = LoadingProgress.fraction(saveLoaded: true, engineReady: true, onlineReady: true, homeReady: false)
        XCTAssertLessThan(a, b)
        XCTAssertLessThan(b, c)
        XCTAssertLessThan(c, 1)
        XCTAssertEqual(LoadingProgress.fraction(saveLoaded: true, engineReady: true, onlineReady: true, homeReady: true), 1)
    }
}
