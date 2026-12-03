import SwiftUI
import Simulation

struct HomeDock: View {
    let summary: NextDayBarSummary
    let dialProgress: Double

    @Environment(GameStore.self) private var store
    @Environment(\.ledgerReduceMotion) private var reduceMotion
    @State private var shown: DecisionCardSummary?
    @State private var seeded = false
    @State private var sheetID: Int?
    private let board = DecisionBoard.shared

    private var live: DecisionCardSummary? {
        guard let e = store.engine, let m = e.pendingDecision else { return nil }
        return DecisionCardSummary.make(m, in: e)
    }

    private var liveID: Int? { store.engine?.pendingDecision?.id }

    var body: some View {
        VStack(spacing: MB.Space.s) {
            if store.dayResult.isActive {
                DayResultCard(player: store.dayResult, onAnswer: { (take: Bool) in store.settleDayOffer(take: take) })
                    .transition(.opacity.combined(with: .scale(scale: 0.97)))
            } else if let shown, !store.isDayTurning {
                HomeDecisionCard(summary: shown, board: board, currencyCode: store.engine?.homeCurrency.country.currencyCode ?? "",
                                 onOpen: { sheetID = shown.id })
            }
            NextDayBar(summary: summary, turning: store.isDayTurning, dialProgress: dialProgress)
        }
        .animation(MBMotion.resolved(.enter), value: store.dayResult.isActive)
        .mbSheet(isPresented: Binding(get: { sheetID != nil }, set: { if !$0 { sheetID = nil } }), detent: .fit) {
            if let id = sheetID { DecisionSheet(id: id, close: { sheetID = nil }) }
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
