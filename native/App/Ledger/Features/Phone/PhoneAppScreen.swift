import SwiftUI
import GameCore
import Simulation
import Businesses

struct PhoneAppScreen: View {
    var app: PhoneApp
    var tab: PhoneTab? = nil
    @Environment(GameStore.self) var store

    var body: some View {
        PhoneAppContent(app: app, tab: tab)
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
    var tab: PhoneTab? = nil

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
        case .marketplace, .rankings, .inbox:
            PhoneTabHost(app: app, tab: tab)
        case .airStay:
            AirStayApp()
        case .techPro:
            TechProApp()
        case .world:
            LevelGuard(feature: .government) { WorldApp() }
        case .desk:
            DeskApp()
        case .goals:
            GoalsApp()
        case .settings:
            SettingsView().mbScreen(title: app.title, accent: app.mbAccent)
        case .profile:
            ProfileView()
        case .admin:
            AdminApp()
        }
    }
}
