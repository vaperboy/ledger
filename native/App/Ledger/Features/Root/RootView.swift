import SwiftUI
import GameCore
import Countries
import Simulation

struct RootView: View {
    @Environment(GameStore.self) var store
    @Environment(OnlineSession.self) private var online
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.ledgerReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.mbMotion) private var motion
    @StateObject private var popups = PopupHost()

    var body: some View {
        @Bindable var store = store
        return ZStack {
            Group {
                if TestHooks.shared.urlsAllowed && (TestHooks.shared.firstLaunch || TestHooks.shared.forceTitle) {
                    StartView()
                } else if let e = store.engine, !store.isLoadingSave, !FoundingCenter.shared.holdsSetup || FoundingCenter.shared.phase == .travelling {
                    if store.showsGameOverPage { GameOverView(engine: e).transition(.opacity) } else { GameShell() }
                } else if !store.isLoadingSave {
                    StartView().onAppear { Perf.launchEnded() }
                }
            }
            .environment(\.mbArrival, LaunchState.shared.arrivalPending)
            if LaunchState.shared.phase != .done || store.isLoadingSave { LaunchLine().transition(.opacity) }
            if FoundingCenter.shared.isActive { FoundingMoment().transition(.identity).zIndex(10) }
        }
        .animation(MBMotion.resolved(.fade, motion), value: store.isLoadingSave)
        .onAppear { TestHookRunner.online = online }
        .onChange(of: store.isLoadingSave) { _, loading in
            if loading { LaunchState.shared.phase = .drawing; LaunchState.shared.arrivalPending = true }
        }
        .background(Theme.page.ignoresSafeArea())
        .scrollDisabled(store.popupOpen)
        .allowsHitTesting(!store.popupOpen)
        .scrollBounceBehavior(.basedOnSize, axes: [.vertical, .horizontal])
        .mbSheet(item: $store.workerPopup, detent: .full) { (w: WorkerPopupRef) -> AnyView in
            AnyView(WorkerProfileSheet(companyID: w.companyID, employeeID: w.id).environment(store))
        }
        .rewardRevealPopup(store)
        .modifier(PostM7Paywall())
        // Inside the popup host's scope: outside it these popups have nowhere to draw and silently never show.
        .modifier(PaywallHost())
        .modifier(PurchaseHost())
        .overlay(alignment: .top) { LinkRewardBanner() }
        .modifier(AccountChoiceHost())
        .modifier(RecapHost())
        .overlay { PopupLayer() }
        .overlay { MBTravelLayer() }
        .overlay { PopupHostLayer(host: popups) }
        .overlay { MBMomentStage() }
        .overlay { MBAlarmStage() }
        .overlay { if store.events.gameOverStarted != nil && !store.gameOverShown { MBGameOverStage() } }
        .overlay(alignment: .top) { MBToastHost() }
        .overlay { MBReceiptHost() }
        .overlay(alignment: .topTrailing) { if FrameMeter.isOn { FrameMeterOverlay() } }
        .environment(\.popupHost, popups)
        .environment(\.outcomeStore, store)
        .environment(store.events)
        .mbSheet(isPresented: Binding(get: { store.errorText != nil }, set: { if !$0 { store.errorText = nil } }), title: store.errorIsSave ? "Not saved" : "Could not open", detent: .fit) {
            MBErrorSheet(title: store.errorIsSave ? "Not saved" : "Could not open", text: store.errorText ?? "", canRetry: store.errorIsSave,
                         onRetry: { store.errorText = nil; store.saveNow() }, onClose: { store.errorText = nil })
        }
        .onChange(of: popups.hasVisible, initial: true) { _, open in
            MBAmbient.shared.covered = open
            if open { store.events.beginTask("sheet") } else { store.events.endTask("sheet") }
        }
        .onChange(of: store.tab == .company && store.depth(.company) == 0, initial: true) { _, home in store.events.onHome = home }
        .onChange(of: store.events.stage?.id) { _, id in if id == nil { store.requestRatingIfDue() } }
        .onChange(of: store.isAdvancing, initial: true) { _, v in MBAmbient.shared.dayTurning = v }
        .onChange(of: scenePhase, initial: true) { _, v in MBAmbient.shared.sceneActive = (v == .active) }
    }
}

struct GameShell: View {
    @Environment(GameStore.self) var store
    @Environment(OnlineSession.self) private var online
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(Entitlements.self) private var ent

    var body: some View {
        Group {
            if sizeClass == .regular { SidebarShell() } else { PhoneShell() }
        }
        .onAppear { Perf.launchEnded() }
        .modifier(CoachTourHost())
        .task { await TestHookRunner.runLaunchHooks(store: store, ent: ent) }
        .task(id: store.engine?.state.week ?? 0) { await online.shareProgress(from: store.engine) }
    }
}

struct PhoneShell: View {
    @Environment(GameStore.self) var store
    @Environment(\.ledgerReduceMotion) private var reduceMotion

    var body: some View {
        MBTabHost { (tab: AppTab) in
            TabContent(tab: tab)
        }
        .environment(\.tabBarClearance, MBTabBar.height + 16)
        .accessibilityAction(.escape) { store.returnToPreviousTab() }
        .overlay(alignment: .bottom) {
            MBTabBar(selection: store.tab, badges: [.phone: store.waitingCount, .company: store.events.homeBadge],
                     locked: Set(AppTab.allCases.filter { store.tabLockReason($0) != nil }),
                     onSelect: { store.selectTab($0) }, onReselect: { store.selectTab($0) })
                .coachAnchor(.tabBar)
        }
    }
}

struct SidebarShell: View {
    @Environment(GameStore.self) var store

    var body: some View {
        NavigationSplitView {
            List(selection: Binding<AppTab?>(get: { store.tab }, set: { if let t = $0, t != store.tab { store.selectTab(t); MBHaptics.play(.select) } })) {
                if let e = store.engine {
                    Section {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(e.state.player.name).textStyle(.headline, weight: .semibold).lineLimit(1)
                            Text("\(e.homeCountry.flag) \(GameCalendar.dateString(week: e.state.week, dayOffset: e.state.day)) · week \(e.state.week + 1)")
                                .textStyle(.caption, tint: Theme.inkFaint).lineLimit(1)
                        }
                        .padding(.vertical, 2)
                        .accessibilityElement(children: .combine)
                    }
                }
                Section {
                    ForEach(AppTab.allCases) { (tab: AppTab) in
                        SidebarLabel(title: tab.title, symbol: store.tabLockReason(tab) != nil ? "lock" : tab.symbol)
                            .badge(tab == .phone ? store.waitingCount : 0)
                            .tag(tab)
                    }
                }
            }
            .navigationTitle("Ledger")
            .scrollContentBackground(.hidden)
            .background(Theme.walnutRaised)
        } detail: {
            TabContent(tab: store.tab).id(store.tab)
        }
    }
}

struct TabContent: View {
    @Environment(GameStore.self) var store
    var tab: AppTab
    var body: some View {
        if store.tabLockReason(tab) != nil {
            Color.clear.ledgerBackground()
        } else {
            unlocked
        }
    }

    @ViewBuilder private var unlocked: some View {
        switch tab {
        case .company: CompaniesView()
        case .custom: CustomTabView()
        case .group: GroupView()
        case .projects: StartupsView()
        case .phone: PhoneHome()
        }
    }
}
