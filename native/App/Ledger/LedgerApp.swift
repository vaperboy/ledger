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
        LandmarkShelf.fundingPage = { (key: CityKey, kind: String) -> AnyView in AnyView(FundProjectScreen(ref: "\(kind).\(key.countryCode).\(key.cityID)")) }
        #if DEBUG
        MainThreadWatchdog.startIfAsked()
        #endif
        Perf.launchBegan()
        Perf.launchStep("app")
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
                .modifier(TestWindowWidth())
                .modifier(ReduceMotionSource())
                .modifier(PhoneStatusBar())
                .modifier(CountryNumbers())
                .environment(store)
                .environment(entitlements)
                .environment(purchases)
                .environment(ads)
                .environment(online)
                .task {
                    store.onNewGame = { await online.resetCloudSave(from: store.engine) }
                    CityShared.shared.onBrowse = { (key: CityKey, holders: [CityHolder]) in store.keepCityNeighbours(key, holders) }
                    AccountSyncCoordinator.shared.cashCorrection = { (difference: Double, booked: Double, sync: Int?) in store.act { (e: inout GameEngine) in e.adoptServerCash(difference, settling: booked, sync: sync) } }
                }
                .task { Analytics.shared.start(sender: OnlineBackend.analyticsSender(online.service)); Analytics.shared.sessionBegan() }
                .task { await store.loadInitialSave(); store.settleClosingSales() }
                .task { purchases.start() }
                .task { await TourWorld.seed(store) }
                .task { OnlineWiring.install(events: store.events); await online.start(); await StoreSession.shared.load(); await OnlineDirectoryCache.refresh(from: online.service); await store.refreshRivals(from: online.service); await FunderShared.shared.load() }
                .task(id: online.isSignedIn && scenePhase == .active) {
                    await online.runPresence(store: store)
                }
                .task(id: online.isSignedIn) { PushAlerts.registerIfAllowed(); await PushAlerts.sync(service: online.service, signedIn: online.isSignedIn); await PushAlerts.report([], service: online.service, signedIn: online.isSignedIn) }
                .onReceive(NotificationCenter.default.publisher(for: PushAlerts.routeArrived)) { (_: Notification) in followPush() }
                .onChange(of: store.engine != nil, initial: true) { _, _ in followPush() }
                .onReceive(NotificationCenter.default.publisher(for: PushAlerts.tokenArrived)) { (_: Notification) in
                    Task { await PushAlerts.sync(service: online.service, signedIn: online.isSignedIn) }
                }
                .onOpenURL { url in if TestHookRunner.handle(url, store: store, ent: entitlements) { return }; if let ref = FundingLink.ref(url) { store.push(.funding(ref)); return }; if online.receive(url: url) { LaunchState.shared.note(.deepLink); store.openApp(.profile) } }
                .tint(MB.brass)
                .onChange(of: store.companyCountries) { _, _ in Task { await store.refreshRivals(from: online.service) } }
                .onChange(of: scenePhase) { _, phase in
                    OnlineLive.shared.setScene(phase)
                    if phase == .background { Analytics.shared.background() }
                    if phase == .active { Analytics.shared.sessionBegan() }
                    if phase == .background {
                        let alerts: [LocalAlert] = store.scheduleReminders()
                        store.noteLeaving(); store.saveForBackground()
                        Task { await PushAlerts.report(alerts, service: online.service, signedIn: online.isSignedIn); await online.shareProgress(from: store.engine) }
                    }
                    if phase == .active { Task { await store.refreshRivals(from: online.service) }; store.syncMissions(); store.settleClosingSales(); Reminders.cancelAll(); Task { await PushAlerts.report([], service: online.service, signedIn: online.isSignedIn) }; if !LaunchState.shared.menuOpen { UserDefaults.standard.removeObject(forKey: GameStore.leftAtKey) }; Task { await purchases.refreshEntitlements() } }
                }
        }
    }

    private func followPush() {
        guard store.engine != nil, let route = PushAlerts.takeRoute() else { return }
        LaunchState.shared.note(.deepLink)
        store.follow(route)
    }
}
