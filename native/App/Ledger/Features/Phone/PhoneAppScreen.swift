import SwiftUI
import GameCore
import Simulation
import Businesses

struct PhoneAppScreen: View {
    var app: PhoneApp
    @Environment(GameStore.self) var store

    var body: some View {
        PhoneAppContent(app: app)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(MB.ground.ignoresSafeArea())
            .environment(\.mbHeaderHelp, app.helpText.map { (t: String) -> MBHeaderHelp in MBHeaderHelp(title: app.title, text: t, key: FirstRunFlags.appHelp(app.rawValue)) })
            .overlay(alignment: .top) {
                Color.clear.frame(height: 88).allowsHitTesting(false).coachAnchor(.appHeader, enabled: store.showsApp(app))
            }
            .onAppear { store.markSeen(app); PhoneLayout.clearRim(app) }
            .onChange(of: store.engine?.state.day) { _, _ in store.markSeen(app) }
    }
}

struct PhoneAppContent: View {
    var app: PhoneApp

    var body: some View {
        switch app {
        case .bank:
            BankApp()
        case .stats:
            StatsApp()
        case .atlas:
            AtlasApp()
        case .market:
            MarketApp()
        case .luxury:
            LuxuryView()
        case .marketplace:
            MarketplaceApp()
        case .airStay:
            AirStayApp()
        case .techPro:
            TechProApp()
        case .store:
            StoreApp()
        case .auctions:
            LevelGuard(feature: .auctions) { AuctionsApp() }
        case .competition:
            CompetitionApp()
        case .rankings:
            RankingsApp()
        case .world:
            LevelGuard(feature: .government) { WorldApp() }
        case .inbox:
            InboxView()
        case .news:
            NewsView()
        case .desk:
            DeskApp()
        case .season:
            GoalsApp()
        case .settings:
            SettingsView().mbScreen(title: app.title, subtitle: app.subtitle, accent: app.mbAccent)
        case .profile:
            ProfileView()
        case .admin:
            AdminApp()
        }
    }
}
