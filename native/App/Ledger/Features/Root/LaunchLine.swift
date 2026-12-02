import SwiftUI
import Observation

/// The launch sequence's state: the gold mark covers loading once per process, then hands over to the screen beneath.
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
    @Environment(\.mbMotion) private var motion
    @State private var drawn: CGFloat = 0
    @State private var bloom: Double = 0
    @State private var ground: Double = 1
    @State private var markOpacity: Double = 1
    @State private var holding = false

    private let size: CGFloat = 96

    private func mark(_ color: Color) -> some View {
        LedgerIcon(svg: MBGlyph.ledgerMark)
            .trim(from: 0, to: drawn)
            .stroke(color, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
            .frame(width: size, height: size)
    }

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                MB.groundDeep.opacity(ground).ignoresSafeArea()
                ZStack {
                    mark(MB.brassHi).blur(radius: 20).opacity(bloom)
                    breathing
                }
                .opacity(markOpacity)
                .position(x: proxy.size.width / 2, y: proxy.size.height * MarkPosition.centreY)
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(ground > 0.01)
        .accessibilityElement()
        .accessibilityLabel("Loading your game")
        .accessibilityHidden(!store.isLoadingSave)
        .task { await run() }
    }

    @ViewBuilder private var breathing: some View {
        if holding && !motion.lowPower {
            PhaseAnimator([0.7, 1.0]) { level in
                mark(MB.brassHi).opacity(level)
            } animation: { _ in
                .easeInOut(duration: 1.2).speed(MBMotion.speed)
            }
        } else {
            mark(MB.brassHi)
        }
    }

    private func run() async {
        let state = LaunchState.shared
        state.phase = .drawing
        ground = 1
        markOpacity = 1
        bloom = 0
        drawn = 0
        if motion.reduceMotion {
            markOpacity = 0
            drawn = 1
            await MBMotion.sleep(0.05)
            withAnimation(MBMotion.fade) { markOpacity = 1 }
            await MBMotion.sleep(0.15)
            await waitForLoad(state)
            state.phase = .revealing
            withAnimation(MBMotion.fade) { ground = 0; markOpacity = 0 }
            await MBMotion.sleep(0.15)
            state.phase = .done
            state.playedThisProcess = true
            await MBMotion.sleep(0.5)
            state.arrivalPending = false
            return
        }
        await MBMotion.sleep(0.05)
        withAnimation(.easeOut(duration: 0.55).speed(MBMotion.speed)) { drawn = 1 }
        await MBMotion.sleep(0.55)
        await waitForLoad(state)
        withAnimation(.easeOut(duration: 0.2).speed(MBMotion.speed)) { bloom = 0.6 }
        await MBMotion.sleep(0.1)
        state.phase = .revealing
        withAnimation(.easeOut(duration: 0.2).speed(MBMotion.speed)) { ground = 0; markOpacity = 0 }
        await MBMotion.sleep(0.1)
        withAnimation(.easeIn(duration: 0.2).speed(MBMotion.speed)) { bloom = 0 }
        await MBMotion.sleep(0.4)
        state.phase = .done
        state.playedThisProcess = true
        await MBMotion.sleep(0.5)
        state.arrivalPending = false
    }

    private func waitForLoad(_ state: LaunchState) async {
        guard store.isLoadingSave else { return }
        state.phase = .holding
        holding = true
        while store.isLoadingSave { await MBMotion.sleep(0.05) }
        holding = false
    }
}
