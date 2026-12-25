import SwiftUI
import GameCore
import Events
import Businesses
import Simulation

struct MBGameOverStage: View {
    @Environment(GameStore.self) private var store
    @Environment(\.ledgerReduceMotion) private var reduceMotion
    @State private var visible = false
    @State private var centred = false
    @State private var rolling = false

    var body: some View {
        if let e = store.engine {
            let over = e.state.gameOver
            let end: Double = over["nw"].isNull ? e.netWorth.total : over["nw"].double
            let from: Double = e.dayHistory.netWorth.last ?? end
            let frame: CGRect = store.events.heroFrame
            GeometryReader { g in
                let centre = CGPoint(x: g.size.width / 2, y: g.size.height / 2)
                let origin: CGPoint = frame == .zero ? centre : CGPoint(x: frame.midX, y: frame.midY)
                VStack(spacing: MB.Space.xs) {
                    Text("Net worth").mbText(.caption, color: MB.inkSoft)
                    figure(e, end: end, from: from)
                }
                .scaleEffect(centred && !reduceMotion ? MBTextRole.displayFigure.size / MBTextRole.heroFigure.size : 1)
                .position(centred || reduceMotion ? centre : origin)
                .opacity(visible ? 1 : 0)
            }
            .ignoresSafeArea()
            .allowsHitTesting(false)
            .task { await run() }
        }
    }

    @ViewBuilder private func figure(_ e: GameEngine, end: Double, from: Double) -> some View {
        if rolling {
            MBRollingFigure(value: end, currency: e.homeCurrency, role: .heroFigure, tint: end < 0 ? MB.loss : nil,
                            start: .value(reduceMotion ? end : from), duration: MBMotion.sweep, feedback: false)
        } else {
            MBRollingFigure(value: from, currency: e.homeCurrency, role: .heroFigure, tint: from < 0 ? MB.loss : nil, feedback: false)
        }
    }

    private func wait(_ ms: Double) async {
        try? await Task.sleep(for: .milliseconds(ms * TestHooks.shared.slow))
    }

    private func run() async {
        if reduceMotion {
            rolling = true
            withAnimation(MBMotion.fade) { visible = true; centred = true }
            await wait(450)
            guard !Task.isCancelled else { return }
            land()
            await wait(150)
            guard !Task.isCancelled else { return }
            withAnimation(MBMotion.fade) { store.gameOverShown = true }
            return
        }
        await wait(900)
        guard !Task.isCancelled else { return }
        visible = true
        withAnimation(MBMotion.zoom) { centred = true }
        await wait(420)
        guard !Task.isCancelled else { return }
        rolling = true
        await wait(1400)
        guard !Task.isCancelled else { return }
        land()
        await wait(80)
        guard !Task.isCancelled else { return }
        withAnimation(MBMotion.enter) { store.gameOverShown = true }
    }

    private func land() {
        MBHaptics.play(.figureLand)
        MBSound.play(.figureLand)
    }
}

struct GameOverView: View {
    @Environment(GameStore.self) var store
    var engine: GameEngine
    @State private var arrivedFromStage = false
    @State private var restarting = false

    var body: some View {
        let s = engine.state
        let over = s.gameOver
        let endWeek = over["week"].isNull ? s.week : over["week"].int
        let endWorth: Double = over["nw"].isNull ? engine.netWorth.total : over["nw"].double
        let causes = BankruptcyRestart.causes(s)
        ZStack(alignment: .top) {
            MBGround()
            MBScroll {
                VStack(alignment: .leading, spacing: MB.Space.s) {
                    MBStatusPill(text: "Bankrupt · " + GameCalendar.dateString(week: endWeek), state: .mark)
                    Text("The books are closed").mbText(.momentTitle, color: MB.ink)
                    MBRollingFigure(value: endWorth, currency: engine.homeCurrency, role: .displayFigure, tint: endWorth < 0 ? MB.loss : nil,
                                    start: arrivedFromStage ? .value(endWorth) : .zero, duration: MBMotion.sweep, feedback: false)
                    Text("\(s.player.name)'s net worth at the end").mbText(.caption, color: MB.inkSoft)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, MB.Space.xl)
                VStack(alignment: .leading, spacing: MB.Space.m) {
                    Text("What went wrong").mbText(.overline, color: MB.inkFaint)
                    ForEach(Array(causes.enumerated()), id: \.offset) { (i: Int, c: BankruptcyCause) in
                        if i > 0 { MBHairline() }
                        Text(c.text).mbText(.body, color: MB.inkBright).fixedSize(horizontal: false, vertical: true)
                            .accessibilityIdentifier("game-over-cause-\(i)")
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .mbCard()
                .mbStagger(0)
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: MB.Space.s) {
                Text("You start over with starting money. Your level, gold and look stay.").mbText(.caption, color: MB.inkFaint)
                Button("Start over") {
                    restarting = true
                    Task { await store.restartAfterBankruptcy(); restarting = false }
                }
                .buttonStyle(MBPrimaryButtonStyle(size: .large))
                .disabled(restarting)
                .accessibilityIdentifier("game-over-start")
            }
            .padding(.horizontal, MB.Space.page)
            .padding(.top, MB.Space.m)
            .padding(.bottom, MB.Space.s)
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
        }
        .onAppear {
            arrivedFromStage = store.events.gameOverStarted != nil
            let spoken = MBMoneyFormat.parts(endWorth, currency: engine.homeCurrency, signed: false, short: false).spoken
            AccessibilityNotification.Announcement("Bankrupt. Final net worth \(spoken).").post()
        }
    }
}
