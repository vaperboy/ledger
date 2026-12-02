import SwiftUI
import UIKit

@main
struct LedgerApp: App {
    @UIApplicationDelegateAdaptor(PushAppDelegate.self) private var pushDelegate
    @State private var store = GameStore()
    @Environment(\.scenePhase) private var scenePhase
    @State private var entitlements: Entitlements
    @State private var purchases: PurchaseManager
    @State private var ads: AdCoordinator
    @State private var online = OnlineSession()

    init() {
        Perf.launchBegan()
        let ent = Entitlements()
        _entitlements = State(initialValue: ent)
        _purchases = State(initialValue: PurchaseManager(entitlements: ent))
        _ads = State(initialValue: AdCoordinator(entitlements: ent))
        let ivory = UIColor(red: 0.937, green: 0.914, blue: 0.875, alpha: 1)
        let serif = UIFont.systemFont(ofSize: 18, weight: .medium).fontDescriptor.withDesign(.serif).map { UIFont(descriptor: $0, size: 18) } ?? UIFont.systemFont(ofSize: 18)
        let bars = UINavigationBarAppearance()
        bars.configureWithTransparentBackground()
        bars.titleTextAttributes = [.foregroundColor: ivory, .font: serif]
        bars.largeTitleTextAttributes = [.foregroundColor: ivory]
        UINavigationBar.appearance().standardAppearance = bars
        UINavigationBar.appearance().compactAppearance = bars
        UINavigationBar.appearance().scrollEdgeAppearance = bars
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .modifier(ReduceMotionSource())
                .environment(store)
                .environment(entitlements)
                .environment(purchases)
                .environment(ads)
                .environment(online)
                .task { await store.loadInitialSave() }
                .task { purchases.start() }
                .task { OnlineWiring.install(events: store.events); await online.start(); await OnlineDirectoryCache.refresh(from: online.service); store.syncPlayerCompanies() }
                .task(id: online.isSignedIn && scenePhase == .active) {
                    await online.runPresence(store: store)
                }
                .task(id: online.isSignedIn) { PushAlerts.registerIfAllowed(); await PushAlerts.sync(service: online.service, signedIn: online.isSignedIn) }
                .onReceive(NotificationCenter.default.publisher(for: PushAlerts.tokenArrived)) { (_: Notification) in
                    Task { await PushAlerts.sync(service: online.service, signedIn: online.isSignedIn) }
                }
                .onOpenURL { url in if TestHookRunner.handle(url, store: store, ent: entitlements) { return }; if online.receive(url: url) { store.openApp(.profile) } }
                .preferredColorScheme(.dark)
                .tint(MB.brass)
                .toggleStyle(LedgerToggleStyle())
                .onChange(of: scenePhase) { _, phase in
                    OnlineLive.shared.setScene(phase)
                    if phase == .background { store.scheduleReminders(); store.noteLeaving(); store.saveForBackground(); Task { await online.shareProgress(from: store.engine) } }
                    if phase == .active { store.syncPlayerCompanies(); store.syncMissions(); Reminders.cancelAll(); store.prepareWelcomeBack(); Task { await purchases.refreshEntitlements() } }
                }
        }
    }
}
