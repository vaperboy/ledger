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

    private var barSummary: NextDayBarSummary? { store.engine.map { NextDayBarSummary.make($0) } }

    var body: some View {
        NavigationStack(path: Binding(get: { store.path(for: .company) }, set: { store.setPath($0, for: .company) })) {
            HomeScreen()
                .modifier(WelcomeBackHost())
                .id(store.rootToken(.company))
                .overlay {
                    MB.scrimNight
                        .opacity(player.nightOpacity)
                        .ignoresSafeArea()
                        .allowsHitTesting(false)
                }
                .overlay {
                    if store.dayTurn.canSkip {
                        Color.clear
                            .contentShape(Rectangle())
                            .ignoresSafeArea()
                            .onTapGesture {
                                player.skip()
                                barModel.summary = barSummary ?? barModel.summary
                                store.skipDayTurn()
                            }
                    }
                }
                .overlay(alignment: .bottom) {
                    NextDayBar(summary: barModel.summary, turning: store.isDayTurning, holding: store.dayTurn.holding, dialProgress: player.dialProgress)
                        .padding(.horizontal, MB.Space.page)
                        .padding(.bottom, NextDayBar.bottomOffset)
                }
                .overlay(alignment: .bottomLeading) {
                    AdGoldBubble()
                        .padding(.leading, MB.Space.page)
                        .padding(.bottom, NextDayBar.bottomOffset + 60 + MB.Space.m)
                }
                .onAppear { if let s = barSummary { barModel.summary = s } }
                .onChange(of: barSummary) { _, s in
                    if let s, !store.isDayTurning { barModel.summary = s }
                }
                .onChange(of: store.dayTurn.phase) { _, phase in player.phaseChanged(phase, reduceMotion: reduceMotion) }
                .onChange(of: store.dayTurn.gate) { _, _ in
                    if let s = barSummary { barModel.summary = s }
                }
                .onAppear { store.endVisits() }
                .navigationTitle("Home")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar(.hidden, for: .navigationBar)
                .mbPageUnder(.company)
                .companyRouteDestinations()
        }
    }
}

enum RunwayText {
    static func of(_ h: CompanyHealth) -> String {
        guard let w = h.runwayWeeks else { return h.profitTTM > 0 || h.label == "New" ? "Self-funding" : "–" }
        return w >= 104 ? "2+ years" : "\(Int(saturating: w)) weeks"
    }
}

struct HealthChip: View {
    var label: String
    var body: some View {
        Chip(text: label, tint: HealthChip.tint(label))
    }
    static func tint(_ label: String) -> Color {
        switch label { case "Thriving", "Healthy": return Theme.gain; case "Tight": return Theme.caution; case "Struggling": return Theme.loss; default: return Theme.ivoryMuted }
    }
}

struct StatusChip: View {
    var company: Company
    var body: some View {
        switch company.status {
        case .setup: Chip(text: "Setting up", tint: Theme.caution)
        case .open: Chip(text: company.cash < 0 ? "Out of cash" : "Open", tint: company.cash < 0 ? Theme.loss : Theme.gain)
        case .closed: Chip(text: "Closed", tint: Theme.ivoryMuted)
        case .sold: Chip(text: "Sold", tint: Theme.ivoryMuted)
        case .bust: Chip(text: "Bankrupt", tint: Theme.loss)
        default: Chip(text: company.status.rawValue.capitalized)
        }
    }
}
