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

    func testColdStartWithSaveOpensTheMenu() {
        let open = StartRule.opensAtLaunch(testLaunch: false, asked: false)
        XCTAssertEqual(StartRule.surface(blocked: false, loading: false, hasGame: true, menuOpen: open), .menu)
        XCTAssertEqual(StartRule.surface(blocked: false, loading: true, hasGame: false, menuOpen: open), .loading)
    }

    func testTheSignInGateNeverCoversTheStartMenu() {
        XCTAssertFalse(StartRule.showsSignInGate(mustSignIn: true, surface: .menu))
        XCTAssertFalse(StartRule.showsSignInGate(mustSignIn: true, surface: .title))
        XCTAssertFalse(StartRule.showsSignInGate(mustSignIn: true, surface: .loading))
        XCTAssertTrue(StartRule.showsSignInGate(mustSignIn: true, surface: .game))
        XCTAssertFalse(StartRule.showsSignInGate(mustSignIn: false, surface: .game))
    }

    func testANewGameStillAsksForTheSignInBeforeTheFounder() {
        XCTAssertEqual(StartRule.newGameStep(termsAccepted: false, mustSignIn: true), .terms)
        XCTAssertEqual(StartRule.newGameStep(termsAccepted: true, mustSignIn: true), .signIn)
        XCTAssertEqual(StartRule.newGameStep(termsAccepted: true, mustSignIn: false), .founder)
    }

    func testTestLaunchSkipsTheMenuUnlessAsked() {
        XCTAssertFalse(StartRule.opensAtLaunch(testLaunch: true, asked: false))
        XCTAssertTrue(StartRule.opensAtLaunch(testLaunch: true, asked: true))
    }

    func testReturningFromBackgroundNeverOpensTheMenu() {
        let closed = StartRule.menuOpen(true, after: .continued)
        XCTAssertFalse(StartRule.menuOpen(closed, after: .returnedFromBackground))
        XCTAssertTrue(StartRule.menuOpen(true, after: .returnedFromBackground))
        XCTAssertEqual(StartRule.surface(blocked: false, loading: false, hasGame: true, menuOpen: closed), .game)
    }

    func testDeepLinkAndNewGameSkipTheMenu() {
        XCTAssertFalse(StartRule.menuOpen(true, after: .deepLink))
        XCTAssertFalse(StartRule.menuOpen(true, after: .newGame))
    }

    func testBlockingScreensComeFirst() {
        XCTAssertEqual(StartRule.surface(blocked: true, loading: false, hasGame: true, menuOpen: true), .blocked)
        XCTAssertEqual(StartRule.surface(blocked: true, loading: false, hasGame: false, menuOpen: false), .blocked)
    }

    func testNoSaveAndFailedLoadShowTheTitleMenu() {
        let open = StartRule.menuOpen(true, after: .noSavedGame)
        XCTAssertEqual(StartRule.surface(blocked: false, loading: false, hasGame: false, menuOpen: open), .title)
        XCTAssertEqual(StartRule.surface(blocked: false, loading: false, hasGame: true, menuOpen: open), .game)
    }

    func testAwayDurationText() {
        XCTAssertEqual(AwayDuration.text(seconds: 200), "3 minutes")
        XCTAssertEqual(AwayDuration.text(seconds: 3_600), "1 hour")
        XCTAssertEqual(AwayDuration.text(seconds: 9 * 3_600), "9 hours")
        XCTAssertEqual(AwayDuration.text(seconds: 3 * 86_400), "3 days")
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
