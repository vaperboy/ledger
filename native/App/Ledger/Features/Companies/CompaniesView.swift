import SwiftUI
import UIKit
import GameCore
import Businesses
import Events
import Simulation

struct CompaniesView: View {
    @Environment(GameStore.self) var store
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var player = HomeTurnPlayer()
    @State private var barModel = HomeBarModel()

    private var showsDock: Bool {
        guard store.awayReport == nil else { return false }
        guard let top = store.path(for: .company).last else { return sizeClass == .regular }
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
                NextDayDock(player: player, model: barModel)
            }
        }
        .animation(MBMotion.resolved(.fade), value: showsDock)
        .dayTurnTracking(player: player, model: barModel)
    }
}

struct NextDayDock: View {
    @Environment(GameStore.self) private var store
    let player: HomeTurnPlayer
    let model: HomeBarModel

    var body: some View {
        NextDayBar(summary: model.summary, turning: store.isDayTurning, dialProgress: player.dialProgress)
            .padding(.horizontal, MB.Space.page)
            .padding(.vertical, MB.Space.s)
            .background(alignment: .bottom) { MBDockBackdrop(height: NextDayBar.height + MB.Space.l) }
            .transition(.opacity)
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
