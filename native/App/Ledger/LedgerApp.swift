import SwiftUI
import UIKit
import Simulation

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
        CrashReporter.shared.start()
        RatingRequest.beginSession()
        let ent = Entitlements()
        _entitlements = State(initialValue: ent)
        _purchases = State(initialValue: PurchaseManager(entitlements: ent))
        _ads = State(initialValue: AdCoordinator(entitlements: ent))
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
                .task {
                    store.onNewGame = { await online.resetCloudSave(from: store.engine) }
                    AccountSyncCoordinator.shared.cashCorrection = { (difference: Double) in store.act { (e: inout GameEngine) in e.adoptServerCash(difference) } }
                }
                .task { Analytics.shared.start(sender: OnlineBackend.analyticsSender(online.service)); Analytics.shared.sessionBegan() }
                .task { await store.loadInitialSave() }
                .task { purchases.start() }
                .task { await TourWorld.seed(store) }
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
                .onChange(of: scenePhase) { _, phase in
                    OnlineLive.shared.setScene(phase)
                    if phase == .background { Analytics.shared.background() }
                    if phase == .active { Analytics.shared.sessionBegan() }
                    if phase == .background { store.scheduleReminders(); store.noteLeaving(); store.saveForBackground(); Task { await online.shareProgress(from: store.engine) } }
                    if phase == .active { store.syncPlayerCompanies(); store.syncMissions(); Reminders.cancelAll(); store.prepareWelcomeBack(); Task { await purchases.refreshEntitlements() } }
                }
        }
    }
}
