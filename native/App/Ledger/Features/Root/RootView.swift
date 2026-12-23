import SwiftUI
import GameCore
import Countries
import Simulation
import OnlineLogic

struct RootView: View {
    @Environment(GameStore.self) var store
    @Environment(OnlineSession.self) private var online
    @Environment(AdCoordinator.self) private var ads
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.ledgerReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.mbMotion) private var motion
    @StateObject private var popups = MBPopupHost()
    @ObservedObject private var season = SeasonModel.shared

    var body: some View {
        @Bindable var store = store
        return ZStack {
            Group {
                if let e = store.engine, !store.isLoadingSave, LaunchState.shared.hasGame(store) {
                    if store.showsGameOverPage { GameOverView(engine: e).transition(.opacity) } else { GameShell() }
                } else {
                    MB.ground
                }
            }
            .environment(\.mbArrival, LaunchState.shared.arrivalPending)
            .accessibilityHidden(startShown)
            if startShown { StartView().transition(.opacity).zIndex(5) }
            if let blocker = LaunchGuard.shared.blocker { LaunchBlockScreen(blocker: blocker).transition(.opacity).zIndex(22) } else if online.noConnection { NoConnectionScreen().transition(.opacity).zIndex(21) } else if online.mustSignInWithApple && online.termsSettled && LaunchState.shared.phase == .done { AppleStartGate().transition(.opacity).zIndex(20) }
            if FoundingCenter.shared.isActive { FoundingMoment().accessibilityAddTraits(.isModal).transition(.identity).zIndex(10) }
        }
        .animation(MBMotion.resolved(.fade, motion), value: store.isLoadingSave)
        .onAppear { TestHookRunner.online = online }
        .task(id: firstScreenShown) { if firstScreenShown { await ads.askTrackingIfNeeded() } }
        .modifier(StartStateSync())
        .background(MB.ground.ignoresSafeArea())
        .scrollDisabled(store.popupOpen)
        .allowsHitTesting(!store.popupOpen)
        .scrollBounceBehavior(.basedOnSize, axes: [.vertical, .horizontal])
        .rewardRevealPopup(store)
        .modifier(PostM7Paywall())
        .modifier(PaywallHost())
        .modifier(PurchaseHost())
        .overlay(alignment: .top) { LinkRewardBanner() }
        .modifier(AccountChoiceHost())
        .modifier(RecapHost())
        .modifier(NextDayCoverHost())
        .modifier(DayReportHost())
        .overlay { if !LaunchState.shared.menuOpen { PopupLayer() } }
        .overlay { MBPopupLayer(host: popups) }
        .overlay { MBRewardFlightHost() }
        .overlay { WhatsNewHost(popups: popups) }
        .overlay { MBMomentStage() }
        .overlay { MBAlarmStage() }
        .overlay { if store.events.gameOverStarted != nil && !store.gameOverShown { MBGameOverStage() } }
        .overlay(alignment: .bottom) { MBToastHost() }
        .overlay { MBReceiptHost() }
        .overlay(alignment: .topTrailing) { if FrameMeter.isOn { FrameMeterOverlay() } }
        #if DEBUG
        .overlay(alignment: .topLeading) { if EventProbe.isOn { EventProbe(popups: popups) } }
        #endif
        .environment(\.mbPopupHost, popups)
        .environment(\.outcomeStore, store)
        .environment(store.events)
        .mbSheet(isPresented: Binding(get: { store.errorText != nil }, set: { if !$0 { store.errorText = nil } }), title: store.errorIsSave ? "Not saved" : "Could not open", detent: .fit) {
            MBErrorSheet(title: store.errorIsSave ? "Not saved" : "Could not open", text: store.errorText ?? "", canRetry: store.errorIsSave,
                         onRetry: { store.errorText = nil; store.saveNow() }, onClose: { store.errorText = nil })
        }
        .mbSheet(isPresented: Binding(get: { store.reminderPromptOpen }, set: { store.reminderPromptOpen = $0 }), title: "Reminders", detent: .fit) {
            ReminderPromptSheet(close: { store.reminderPromptOpen = false })
        }
        .onChange(of: popups.hasVisible, initial: true) { _, open in
            MBAmbient.shared.covered = open
            if open { store.events.beginTask("sheet") } else { store.events.endTask("sheet") }
        }
        .onChange(of: store.tab == .company && store.depth(.company) == 0, initial: true) { _, home in store.events.onHome = home }
        .onChange(of: store.events.stage?.id) { _, id in if id == nil { store.requestRatingIfDue() } }
        .onChange(of: store.isAdvancing, initial: true) { _, v in MBAmbient.shared.dayTurning = v }
        .onChange(of: scenePhase, initial: true) { _, v in MBAmbient.shared.sceneActive = (v == .active) }
        .task(id: online.isSignedIn && scenePhase == .active) {
            guard online.isSignedIn, scenePhase == .active else { return }
            await LaunchGuard.shared.check(service: online.service)
            await CrashReporter.shared.flush(service: online.service)
        }
        .environment(\.mbScreenBackground, MBSkinCatalog.background(season.pass.equipped[SeasonReward.Kind.screenBackground.rawValue]))
        .mbInputGated()
    }

    private var startShown: Bool { LaunchState.shared.surface(store) != .game }

    private var firstScreenShown: Bool { LaunchState.shared.phase == .done && !store.isLoadingSave && !LaunchState.shared.menuOpen && !FoundingCenter.shared.isActive }
}

private struct StartStateSync: ViewModifier {
    @Environment(GameStore.self) private var store

    private var noSavedGame: Bool { !store.isLoadingSave && store.engine == nil }
    private var startShown: Bool { LaunchState.shared.surface(store) != .game }

    func body(content: Content) -> some View {
        content
            .onChange(of: store.isLoadingSave) { _, loading in
                if loading { LaunchState.shared.reload() }
            }
            .onChange(of: noSavedGame, initial: true) { _, none in
                if none { LaunchState.shared.note(.noSavedGame) }
            }
            .onChange(of: startShown, initial: true) { _, shown in store.events.setStartCovers(shown) }
            .onChange(of: LaunchState.shared.menuOpen, initial: true) { _, open in
                if !open { store.finishWelcomeBack() }
            }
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
        .task(id: store.engine?.state.week ?? 0) { await online.shareProgress(from: store.engine, trigger: .weekPlayed) }
    }
}

struct PhoneShell: View {
    @Environment(GameStore.self) var store
    @Environment(\.ledgerReduceMotion) private var reduceMotion
    @State private var barTop: CGFloat?

    var body: some View {
        MBTabHost { (tab: AppTab) in
            TabContent(tab: tab)
        }
        .environment(\.mbTabBarTop, showsBar ? barTop : nil)
        .accessibilityAction(.escape) { store.returnToPreviousTab() }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if showsBar {
                MBTabBar(left: side(PhoneShell.leftTabs), right: side(PhoneShell.rightTabs), selection: store.tab,
                         badges: [.phone: store.waitingCount],
                         locked: Set(store.shownTabs.filter { store.tabLockReason($0) != nil }),
                         onSelect: { store.selectTab($0) }, onReselect: { store.selectTab($0) },
                         selectedTint: barTint) {
                    if store.tab == .company && store.depth(.company) == 0 {
                        NextDayOrb()
                    } else {
                        HomeOrb(badge: store.events.homeBadge, onHome: { store.selectTab(.company) })
                    }
                }
                .background(alignment: .bottom) {
                    LinearGradient(stops: [.init(color: MB.ground.opacity(0), location: 0), .init(color: MB.ground.opacity(0.92), location: 0.4), .init(color: MB.ground, location: 1)], startPoint: .top, endPoint: .bottom)
                        .ignoresSafeArea(edges: .bottom)
                        .allowsHitTesting(false)
                }
                .onGeometryChange(for: CGFloat.self) { (g: GeometryProxy) -> CGFloat in g.frame(in: .global).minY } action: { (y: CGFloat) in barTop = y }
                .transition(.opacity)
            }
        }
        .animation(MBMotion.resolved(.fade), value: showsBar)
    }

    static let leftTabs: [String] = [AppTab.build.rawValue, AppTab.group.rawValue]
    static let rightTabs: [String] = [AppTab.phone.rawValue, AppTab.custom.rawValue]

    private func side(_ ids: [String]) -> [AppTab] {
        ids.compactMap { (id: String) -> AppTab? in AppTab(rawValue: id) }.filter { (t: AppTab) -> Bool in store.shownTabs.contains(t) }
    }

    private var barTint: Color {
        if let id = store.path(for: store.tab).last?.companyID, let e = store.engine, let co = e.state.company(id) {
            return CompanyLook.of(hue: e.companyStyle(companyID: id).theme, tradeID: co.type).accent
        }
        guard store.tab == .phone, let look = store.phonePath.compactMap({ (r: NavRoute) -> MBAppLook? in r.look }).last else { return MB.brassHi }
        return look.barTint
    }

    private var showsBar: Bool { !(store.path(for: store.tab).last?.coversTabBar ?? false) }
}

struct SidebarShell: View {
    @Environment(GameStore.self) var store

    var body: some View {
        NavigationSplitView {
            ScrollView {
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    if let e = store.engine {
                        VStack(alignment: .leading, spacing: MB.Space.xxs) {
                            Text(ProfileLocal.shared.shown(e.state.player.name)).mbText(.name)
                            Text("\(e.homeCountry.flag) \(GameCalendar.dateString(week: e.state.week, dayOffset: e.state.day)) · week \(e.state.week + 1)")
                                .mbText(.caption, color: MB.inkFaint)
                        }
                        .padding(.horizontal, MB.Space.m)
                        .padding(.vertical, MB.Space.s)
                        .accessibilityElement(children: .combine)
                    }
                    ForEach(store.shownTabs) { (tab: AppTab) in
                        sidebarRow(tab)
                    }
                }
                .padding(MB.Space.s)
            }
            .navigationTitle("Ledger")
            .background(MB.chromeTop)
        } detail: {
            TabContent(tab: store.tab).id(store.tab)
        }
    }

    private func sidebarRow(_ tab: AppTab) -> some View {
        let chosen = tab == store.tab
        return Button {
            if !chosen { store.selectTab(tab); MBHaptics.play(.select) }
        } label: {
            HStack(spacing: MB.Space.s) {
                SidebarLabel(title: tab.title, icon: store.tabLockReason(tab) != nil ? .lock : tab.mbIcon)
                    .mbText(.body, color: chosen ? MB.ink : MB.inkSoft)
                Spacer(minLength: MB.Space.s)
                if tab == .phone && store.waitingCount > 0 { MBBadge(count: store.waitingCount) }
            }
            .padding(.horizontal, MB.Space.m)
            .frame(minHeight: MB.Space.touch)
            .background(RoundedRectangle(cornerRadius: MB.Radius.control, style: .continuous).fill(chosen ? MB.selectedTop : Color.clear))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(chosen ? .isSelected : [])
    }
}

struct TabContent: View {
    @Environment(GameStore.self) var store
    var tab: AppTab
    var body: some View {
        Group {
            if store.tabLockReason(tab) != nil {
                LockedTabScreen(tab: tab)
            } else {
                unlocked
            }
        }
        .mbArea(tab.rootArea)
    }

    @ViewBuilder private var unlocked: some View {
        switch tab {
        case .company: CompaniesView()
        case .build: BuildTabView(tab: .build)
        case .custom: CustomTabView()
        case .group: GroupView()
        case .phone: PhoneHome()
        }
    }
}
