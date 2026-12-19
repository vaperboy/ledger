import SwiftUI
import Simulation

struct HomeDecisionSlot: View {
    @Environment(GameStore.self) private var store
    @Environment(\.ledgerReduceMotion) private var reduceMotion
    @State private var shown: DecisionCardSummary?
    @State private var seeded = false
    private let board = DecisionBoard.shared

    private var live: DecisionCardSummary? {
        guard let e = store.engine, let m = e.pendingDecision else { return nil }
        return DecisionCardSummary.make(m, in: e)
    }

    private var liveID: Int? { store.engine?.pendingDecision?.id }

    var body: some View {
        VStack(spacing: 0) {
            if let shown, !store.isDayTurning, store.shownDecision != .message(shown.id) {
                DecisionPanel(summary: shown, currencyCode: store.engine?.homeCurrency.country.currencyCode ?? "")
            }
        }
        .task(id: liveID) { await settle() }
        .onChange(of: store.isDayTurning) { _, turning in
            if !turning { Task { await settle() } }
        }
    }

    private func settle() async {
        guard !store.isDayTurning else { return }
        if let live {
            guard shown?.id != live.id else { return }
            withAnimation(MBMotion.enter) { shown = live }
            if seeded {
                MBHaptics.play(.cardLand)
                MBSound.play(.toast)
            }
            seeded = true
            return
        }
        seeded = true
        guard let old = shown else { return }
        if board.resolved[old.id] != nil {
            await MBMotion.sleep(reduceMotion ? 0.8 : 1.4)
            guard !Task.isCancelled else { return }
        }
        withAnimation(MBMotion.exit) { shown = nil }
        board.clearResolved()
    }
}
