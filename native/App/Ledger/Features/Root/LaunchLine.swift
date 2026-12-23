import SwiftUI
import Observation
import OnlineLogic

@MainActor @Observable
final class LaunchState {
    enum Phase { case drawing, holding, revealing, done }

    static let shared = LaunchState()

    var phase: Phase = .drawing
    var arrivalPending = true
    var playedThisProcess = false
    private(set) var menuOpen: Bool
    private(set) var newGameStarted = false
    private(set) var loadCount = 0

    private init() {
        menuOpen = StartRule.opensAtLaunch(testLaunch: TestHooks.shared.automated, asked: TestHooks.shared.startMenuAsked)
    }

    func note(_ event: StartEvent) {
        if event == .newGame { newGameStarted = true }
        let next = StartRule.menuOpen(menuOpen, after: event)
        if next != menuOpen { menuOpen = next }
    }

    func reload() {
        phase = .drawing
        arrivalPending = true
        loadCount += 1
    }

    func hasGame(_ store: GameStore) -> Bool {
        let firstLaunch = TestHooks.shared.urlsAllowed && TestHooks.shared.firstLaunch && !newGameStarted
        return store.engine != nil && !firstLaunch
    }

    func surface(_ store: GameStore, blocked: Bool = false) -> StartSurface {
        StartRule.surface(blocked: blocked, loading: phase != .done || store.isLoadingSave, hasGame: hasGame(store), menuOpen: menuOpen)
    }
}

enum MarkPosition {
    static let centreY: CGFloat = 0.40
}

struct LaunchFoot: View {
    var fraction: Double

    var body: some View {
        VStack(spacing: MB.Space.l) {
            Spacer()
            Text(LoadingTips.tonight)
                .mbText(.caption, color: MB.inkSoft)
                .multilineTextAlignment(.center)
                .padding(.horizontal, MB.Space.xl)
            LoadingProgressLine(fraction: fraction)
                .padding(.horizontal, MB.Space.xxl)
        }
        .padding(.bottom, MB.Space.stageFoot)
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }
}
