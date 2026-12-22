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
}

enum MarkPosition {
    static let centreY: CGFloat = 0.40
}

struct LaunchLine: View {
    @Environment(GameStore.self) private var store
    @Environment(OnlineSession.self) private var online
    @Environment(\.mbMotion) private var motion
    @State private var drawn: CGFloat = 0
    @State private var cover: Double = 1
    @State private var fraction: Double = 0
    @State private var finishing = false
    @State private var timedOut = false

    private let size: CGFloat = 96
    private let waitLimit: Double = 12

    private var skipsNetwork: Bool { TestHooks.shared.urlsAllowed || NSClassFromString("XCTestCase") != nil }

    private var onlineReady: Bool {
        skipsNetwork || timedOut || !Terms.accepted || !online.service.createsAccountsItself || online.isSignedIn || online.noConnection || LaunchGuard.shared.blocker != nil
    }

    private var target: Double {
        LoadingProgress.fraction(saveLoaded: !store.isLoadingSave, engineReady: !store.isLoadingSave, onlineReady: onlineReady, homeReady: finishing)
    }

    private var playsVideo: Bool { !motion.reduceMotion && !TestHooks.shared.calm }

    private func mark(_ color: Color) -> some View {
        MBSVGShape(svg: MBGlyph.ledgerMark)
            .trim(from: 0, to: drawn)
            .stroke(color, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
            .frame(width: size, height: size)
    }

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                MB.groundDeep.ignoresSafeArea()
                LoadingBackdrop(playing: playsVideo)
                VStack(spacing: MB.Space.m) {
                    mark(MB.brassHi)
                    Text("Ledger").mbText(.momentTitle, color: MB.ink)
                }
                .position(x: proxy.size.width / 2, y: proxy.size.height * MarkPosition.centreY)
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
            }
            .opacity(cover)
        }
        .ignoresSafeArea()
        .allowsHitTesting(cover > 0.01)
        .accessibilityElement()
        .accessibilityLabel("Loading your game")
        .accessibilityHidden(!store.isLoadingSave)
        .onChange(of: target, initial: true) { _, value in
            withAnimation(MBMotion.timed(.easeOut, MBMotion.short).speed(MBMotion.speed)) { fraction = max(fraction, value) }
        }
        .task { await run() }
    }

    private func run() async {
        let state = LaunchState.shared
        state.phase = .drawing
        cover = 1
        drawn = 0
        finishing = false
        timedOut = false
        if motion.reduceMotion {
            drawn = 1
        } else {
            withAnimation(MBMotion.timed(.easeOut, MBMotion.short).speed(MBMotion.speed)) { drawn = 1 }
        }
        await MBMotion.sleep(motion.reduceMotion ? 0.05 : 0.3)
        state.phase = .holding
        var waited = 0.0
        while store.isLoadingSave || !onlineReady {
            await MBMotion.sleep(0.05)
            waited += 0.05
            if waited >= waitLimit { timedOut = true }
        }
        finishing = true
        await MBMotion.sleep(0.2)
        state.phase = .revealing
        withAnimation(MBMotion.timed(.easeOut, MBMotion.short).speed(MBMotion.speed)) { cover = 0 }
        await MBMotion.sleep(0.3)
        state.phase = .done
        state.playedThisProcess = true
        await MBMotion.sleep(0.3)
        state.arrivalPending = false
    }
}
