import SwiftUI
import GameCore
import Countries
import Simulation
import OnlineLogic

struct RootView: View {
    @Environment(GameStore.self) private var store
    @StateObject private var popups = MBPopupHost()
    @ObservedObject private var season = SeasonModel.shared

    var body: some View {
        RootLayers(popups: popups)
            .modifier(RootFrontLayers(popups: popups))
            .environment(\.mbPopupHost, popups)
            .environment(\.outcomeStore, store)
            .environment(store.events)
            .modifier(RootSheets())
            .modifier(RootWatch(popups: popups))
            .modifier(RootTasks())
            .environment(\.mbScreenBackground, MBSkinCatalog.background(season.pass.equipped[SeasonReward.Kind.screenBackground.rawValue]))
            .modifier(PopupPlace())
            .mbInputGated()
    }
}

private struct RootFrontLayers: ViewModifier {
    @ObservedObject var popups: MBPopupHost

    func body(content: Content) -> some View {
        content
            .overlay(alignment: .bottom) { MBToastHost() }
            .overlay { MBReceiptHost() }
            .modifier(CoachTourHost())
            .overlay(alignment: .topTrailing) { if FrameMeter.isOn { FrameMeterOverlay() } }
            .overlay(alignment: .bottomLeading) { if NavMeter.isOn { NavMeterProbe() } }
            #if DEBUG
            .overlay(alignment: .topLeading) { if EventProbe.isOn { EventProbe(popups: popups) } }
            #endif
    }
}

private struct RootSheets: ViewModifier {
    @Environment(GameStore.self) private var store
    @Environment(OnlineSession.self) private var online

    func body(content: Content) -> some View {
        content
            .mbSheet(isPresented: Binding(get: { store.errorText != nil }, set: { if !$0 { store.errorText = nil } }), title: store.errorIsSave ? "Not saved" : "Could not open", detent: .card) {
                MBErrorSheet(title: store.errorIsSave ? "Not saved" : "Could not open", text: store.errorText ?? "", canRetry: store.errorIsSave,
                             onRetry: { store.errorText = nil; store.saveNow() }, onClose: { store.errorText = nil })
            }
            .fullScreenCover(isPresented: Binding(get: { store.reminderPromptOpen }, set: { store.reminderPromptOpen = $0 })) {
                ReminderPromptSheet(close: { store.reminderPromptOpen = false })
            }
            .mbSheet(item: Binding(get: { online.leaseIssue }, set: { online.leaseIssue = $0 }), title: { (issue: LeaseIssue) -> String in issue == .otherDevice ? "Open on another device" : "A newer saved game" }, detent: .page) { (issue: LeaseIssue) in
                DeviceLeaseSheet(issue: issue)
            }
    }
}

private struct RootWatch: ViewModifier {
    @Environment(GameStore.self) private var store
    @Environment(\.scenePhase) private var scenePhase
    @ObservedObject var popups: MBPopupHost

    func body(content: Content) -> some View {
        content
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

private struct RootTasks: ViewModifier {
    @Environment(OnlineSession.self) private var online
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.displayScale) private var displayScale
    @ObservedObject private var season = SeasonModel.shared

    func body(content: Content) -> some View {
        content
            .task(id: online.isSignedIn && scenePhase == .active) {
                guard online.isSignedIn, scenePhase == .active else { return }
                await LaunchGuard.shared.check(service: online.service)
                await CrashReporter.shared.flush(service: online.service)
            }
            .task(id: season.pass.equipped) {
                for kind in [SeasonReward.Kind.screenBackground, SeasonReward.Kind.backdrop] {
                    if let reward = SeasonRewards.item(season.pass.equipped[kind.rawValue] ?? "") { await BackdropPicture.prepare(reward, slot: kind.rawValue, scale: displayScale) }
                }
            }
    }
}

private struct RootLayers: View {
    @Environment(GameStore.self) private var store
    @Environment(OnlineSession.self) private var online
    @Environment(\.mbMotion) private var motion
    @ObservedObject var popups: MBPopupHost

    var body: some View {
        ZStack {
            RootGame()
                .environment(\.mbArrival, LaunchState.shared.arrivalPending)
                .accessibilityHidden(true, isEnabled: startShown)
            if startShown { StartView().transition(.opacity).zIndex(5) }
            if let blocker = LaunchGuard.shared.blocker { LaunchBlockScreen(blocker: blocker).transition(.opacity).zIndex(22) } else if online.noConnection { NoConnectionScreen().transition(.opacity).zIndex(21) } else if StartRule.showsSignInGate(mustSignIn: online.mustSignInWithApple && online.termsSettled, surface: LaunchState.shared.surface(store)) { AppleStartGate(close: { LaunchState.shared.note(.asked) }).transition(.opacity).zIndex(20) }
            if FoundingCenter.shared.isActive { FoundingMoment().accessibilityAddTraits(.isModal).transition(.identity).zIndex(10) }
        }
        .animation(MBMotion.resolved(.fade, motion), value: store.isLoadingSave)
        .onAppear { TestHookRunner.online = online }
        .modifier(StartStateSync())
        .modifier(MoneyTroubleLanding())
        .background(MB.ground.ignoresSafeArea())
        .scrollDisabled(store.popupOpen)
        .allowsHitTesting(!store.popupOpen)
        .accessibilityHidden(true, isEnabled: popups.hasVisible)
        .scrollBounceBehavior(.basedOnSize, axes: [.vertical, .horizontal])
        .modifier(RootPayHosts())
        .modifier(RootStages(popups: popups))
    }

    private var startShown: Bool { LaunchState.shared.surface(store) != .game }
}

private struct RootGame: View {
    @Environment(GameStore.self) private var store

    var body: some View {
        Group {
            if !store.isLoadingSave, LaunchState.shared.hasGame(store) {
                if store.showsGameOverPage { GameOverPage().transition(.opacity) } else { GameShell() }
            } else {
                MB.ground
            }
        }
    }
}

private struct RootPayHosts: ViewModifier {
    @Environment(GameStore.self) private var store

    func body(content: Content) -> some View {
        content
            .rewardRevealPopup(store)
            .modifier(StarterOffer())
            .modifier(PurchaseHost())
            .overlay(alignment: .top) { LinkRewardBanner() }
            .modifier(AccountChoiceHost())
            .accountPage()
            .modifier(NextDayCoverHost())
            .modifier(DayReportHost())
    }
}

private struct RootStages: ViewModifier {
    @Environment(GameStore.self) private var store
    @ObservedObject var popups: MBPopupHost

    func body(content: Content) -> some View {
        content
            .overlay { if !LaunchState.shared.menuOpen { PopupLayer() } }
            .overlay { MBPopupLayer(host: popups) }
            .overlay { MBRewardFlightHost() }
            .overlay { WhatsNewHost(popups: popups) }
            .overlay { MBMomentStage() }
            .overlay { MBAlarmStage() }
            .overlay { if store.events.gameOverStarted != nil && !store.gameOverShown { MBGameOverStage() } }
    }
}

private struct PopupPlace: ViewModifier {
    @Environment(GameStore.self) private var store

    private var place: MBPopupLook? {
        guard LaunchState.shared.surface(store) == .game else { return nil }
        return MBPopupLook.place(tab: store.tab, path: store.path(for: store.tab), company: { (id: Int) -> MBAppLook? in
            store.engine.flatMap { (e: GameEngine) -> MBAppLook? in CompanyColours.look(e, id) }
        })
    }

    func body(content: Content) -> some View {
        content.environment(\.mbPlaceLook, place)
    }
}

private struct StartStateSync: ViewModifier {
    @Environment(GameStore.self) private var store

    private var noSavedGame: Bool { !store.isLoadingSave && !store.hasEngine }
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

private struct GameOverPage: View {
    @Environment(GameStore.self) private var store

    var body: some View {
        if let e = store.engine { GameOverView(engine: e) }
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
        .task { store.prepareMapScreens() }
        .task(id: store.engine?.state.companies.count ?? 0) { store.prepareCompanyScreens() }
        .task { await TestHookRunner.runLaunchHooks(store: store, ent: ent) }
        .task(id: SeasonModel.shared.pass.equipped) { await NamePlateFace.prepare(worn: SeasonModel.shared.pass.equipped) }
        .task(id: store.engine?.state.week ?? 0) { await online.shareProgress(from: store.engine, trigger: .weekPlayed) }
    }
}

struct PhoneShell: View {
    @Environment(GameStore.self) var store
    @State private var travel = TabTravel()
    @State private var barTop: CGFloat?

    var body: some View {
        MBTabHost(travel: travel) { (tab: AppTab) in
            TabContent(tab: tab)
        }
        .environment(\.mbTabBarTop, showsBar ? barTop : nil)
        .accessibilityAction(.escape) { store.escapeBack() }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if showsBar {
                TabDock(travel: travel)
                    .onGeometryChange(for: CGFloat.self) { (g: GeometryProxy) -> CGFloat in g.frame(in: .global).minY } action: { (y: CGFloat) in barTop = y }
                    .transition(.opacity)
            }
        }
        .animation(MBMotion.resolved(.fade), value: showsBar)
    }

    private var showsBar: Bool { !(store.path(for: store.tab).last?.coversTabBar ?? false) }
}

struct TabDock: View {
    let travel: TabTravel
    @Environment(GameStore.self) private var store
    @Environment(\.mbMotion) private var motion
    @ObservedObject private var season = SeasonModel.shared
    @State private var player = HomeTurnPlayer()
    @State private var model = HomeBarModel()

    private var tabs: [AppTab] {
        let shown: [AppTab] = store.shownTabs
        return MBTabOrder.barOrder.filter { (t: AppTab) -> Bool in shown.contains(t) }
    }

    private var locked: Set<AppTab> { Set(tabs.filter { (t: AppTab) -> Bool in store.tabLockReason(t) != nil }) }

    private var slides: Bool { !motion.reduceMotion && !TestHooks.shared.calm }

    private var palettes: [AppTab: TabShades] {
        let own: TabPalette = TabPalette(player: PlayerLook.current(store))
        return Dictionary(uniqueKeysWithValues: MBTabOrder.barOrder.map { (t: AppTab) in (t, TabShades(grounded(t, own: own))) })
    }

    private func grounded(_ tab: AppTab, own: TabPalette) -> TabPalette {
        var page: TabPalette = palette(tab, own: own)
        if let floor = PageChrome.floor(path: store.path(for: tab), offSheet: BankDisplay.shared.offSheet) { page.floor = floor }
        return page
    }

    private func palette(_ tab: AppTab, own: TabPalette) -> TabPalette {
        if let page = travel.overrides[tab] { return page }
        if let company = companyPalette(tab) { return company }
        if let look = store.path(for: tab).compactMap({ (r: NavRoute) -> MBAppLook? in r.look }).last { return TabPalette(look: look) }
        switch tab {
        case .build:
            if store.mapShown && store.path(for: tab).isEmpty { return .map }
            var map: TabPalette = TabPalette(look: .land)
            map.floor = MBAppLook.land.raised
            return map
        case .phone: return store.phonePath.isEmpty ? own : TabPalette(look: .phoneHome)
        case .custom: return .store
        case .company, .group: return own
        }
    }

    private func companyPalette(_ tab: AppTab) -> TabPalette? {
        guard let id = store.path(for: tab).last?.coloursOf, let e = store.engine, let co = e.state.company(id) else { return nil }
        return TabPalette(company: CompanyLook.of(hue: e.companyStyle(companyID: id).theme, tradeID: co.type))
    }

    var body: some View {
        let shades: [AppTab: TabShades] = palettes
        let shown: [AppTab] = tabs
        let shut: Set<AppTab> = locked
        let barred: Set<AppTab> = shut.subtracting([.group])
        MBTabBar(travel: travel, tabs: shown, selection: store.tab, badges: [.phone: store.waitingCount], locked: shut,
                 home: TabHomeState.make(store: store, summary: model.summary, dialProgress: player.dialProgress),
                 onTap: { (t: AppTab) in tap(t) }, onNextDay: { store.tapNextDay() }, onRelease: { release() })
            .dayTurnTracking(player: player, model: model)
            .onAppear {
                connect()
                travel.configure(stops: shown, locked: barred)
                travel.paint(shades)
            }
            .onChange(of: shown) { (_: [AppTab], now: [AppTab]) in travel.configure(stops: now, locked: barred) }
            .onChange(of: barred) { (_: Set<AppTab>, now: Set<AppTab>) in travel.configure(stops: shown, locked: now) }
            .onChange(of: shades) { (old: [AppTab: TabShades], now: [AppTab: TabShades]) in
                if TabShades.flips(old, now) { travel.paint(now) } else { withAnimation(MBMotion.zoom) { travel.paint(now) } }
            }
    }

    private func connect() {
        let game: GameStore = store
        let bar: TabTravel = travel
        bar.onArrive = { [weak bar] (t: AppTab) in
            if game.tab != t { game.selectTab(t) }
            if game.tab != t { bar?.follow(game.tab, animated: true) }
        }
        travel.onPass = { MBHaptics.play(.tick) }
    }

    private func tap(_ tab: AppTab) {
        if store.tabLockReason(tab) != nil && tab != .group {
            store.selectTab(tab)
            travel.nudge(toward: tab)
        } else if tab == store.tab && travel.heading == tab {
            MBHaptics.play(.tick)
            store.selectTab(tab)
        } else {
            MBHaptics.play(.select)
            MBSound.play(.select)
            NavMeter.begin("tab")
            travel.go(to: tab, animated: slides)
        }
    }

    private func release() {
        let before: AppTab = store.tab
        let refused: AppTab? = travel.endDrag(animated: slides)
        if travel.heading != before { MBSound.play(.select) }
        if let refused, refused != .group { store.selectTab(refused) }
    }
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
            .navigationTitle("Magnate")
            .background(MB.chromeTop)
        } detail: {
            ZStack {
                TabContent(tab: store.tab).id(store.tab).transition(.opacity)
            }
            .mbZoomScope()
            .animation(MBMotion.fade, value: store.tab)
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
