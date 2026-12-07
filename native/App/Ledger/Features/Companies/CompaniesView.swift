import SwiftUI
import UIKit
import GameCore
import Businesses
import Events
import Simulation

struct CompaniesView: View {
    @Environment(GameStore.self) var store
    @Environment(\.ledgerReduceMotion) private var reduceMotion
    @State private var player = HomeTurnPlayer()
    @State private var barModel = HomeBarModel()

    private var barSummary: NextDayBarSummary? { store.engine.map { NextDayBarSummary.make($0, hold: store.dayHold) } }

    private var showsDock: Bool {
        guard store.awayReport == nil else { return false }
        guard let top = store.path(for: .company).last else { return true }
        return top.carriesDayDock
    }

    var body: some View {
        VStack(spacing: 0) {
            NavigationStack(path: Binding(get: { store.path(for: .company) }, set: { store.setPath($0, for: .company) })) {
                HomeScreen()
                    .modifier(WelcomeBackHost())
                    .id(store.rootToken(.company))
                    .overlay {
                        if store.dayTurn.canSkip {
                            Color.clear
                                .contentShape(Rectangle())
                                .ignoresSafeArea()
                                .onTapGesture {
                                    store.skipDayTurn()
                                }
                        }
                    }
                    .onAppear { store.endVisits() }
                    .navigationTitle("Home")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar(.hidden, for: .navigationBar)
                    .mbPageUnder(.company)
                    .companyRouteDestinations()
            }
            if showsDock {
                NextDayBar(summary: barModel.summary, turning: store.isDayTurning, dialProgress: player.dialProgress)
                    .padding(.horizontal, MB.Space.page)
                    .padding(.vertical, MB.Space.s)
                    .background(alignment: .bottom) { MBDockBackdrop(height: NextDayBar.height + MB.Space.l) }
                    .transition(.opacity)
            }
        }
        .animation(MBMotion.resolved(.fade), value: showsDock)
        .onAppear { if let s = barSummary { barModel.summary = s } }
        .onChange(of: barSummary) { _, s in
            if let s, !store.isDayTurning { barModel.summary = s }
        }
        .onChange(of: store.dayTurn.phase) { _, phase in player.phaseChanged(phase, reduceMotion: reduceMotion) }
        .onChange(of: store.dayTurn.gate) { _, _ in
            var t = Transaction()
            t.disablesAnimations = true
            withTransaction(t) {
                player.landed()
                if let s = barSummary { barModel.summary = s }
            }
        }
    }
}

struct HealthChip: View {
    var label: String
    var body: some View {
        MBStatusDot(text: label, tint: HealthChip.tint(label))
    }
    static func tint(_ label: String) -> Color {
        switch label { case "Thriving", "Healthy": return MB.gain; case "Tight": return MB.caution; case "Struggling": return MB.loss; default: return MB.inkSoft }
    }
}
