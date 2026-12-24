import SwiftUI
import GameCore
import Countries
import SaveSystem
import Simulation
import Finance
import OnlineLogic

struct StartView: View {
    private enum Flow { case home, terms, signIn, founder }

    private static let countryBook: [Country] = (try? CountryBook.bundled().countries) ?? []
    private static let columnWidth: CGFloat = 520
    private static let shortScreen: CGFloat = 700

    @Environment(GameStore.self) private var store
    @Environment(OnlineSession.self) private var online
    @Environment(\.mbMotion) private var motion
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dynamicTypeSize) private var type
    @State private var flow: Flow = .home
    @State private var summary: SaveSummary?
    @State private var currency: Currency?
    @State private var pending: PendingAction?
    @State private var showSettings = false
    @State private var showWhatsNew = false
    @State private var continueAfterTerms = false
    @State private var resumeAfterSignIn = false
    @State private var settled = false
    @State private var drawn: CGFloat = 0
    @State private var cover: Double = 1
    @State private var fraction: Double = 0
    @State private var finishing = false
    @State private var timedOut = false
    @State private var logoHeight: CGFloat = 142

    private let waitLimit: Double = 12

    private var launch: LaunchState { LaunchState.shared }
    private var loadedGame: Bool { launch.hasGame(store) }
    private var hasSave: Bool { loadedGame || (!TestHooks.shared.firstLaunch && store.hasSavedGame) }

    private var leftHome: Bool { store.tab != .company || store.depth(store.tab) > 0 }

    private var skipsNetwork: Bool { TestHooks.shared.urlsAllowed || NSClassFromString("XCTestCase") != nil }

    private var onlineReady: Bool {
        skipsNetwork || timedOut || !Terms.accepted || !online.service.createsAccountsItself || online.isSignedIn || online.isGuest || online.noConnection || LaunchGuard.shared.blocker != nil
    }

    private var target: Double {
        LoadingProgress.fraction(saveLoaded: !store.isLoadingSave, engineReady: !store.isLoadingSave, onlineReady: onlineReady, homeReady: finishing)
    }

    private var playsVideo: Bool { flow == .home && scenePhase == .active && !motion.reduceMotion && !TestHooks.shared.calm }

    private var replacedLine: String {
        if loadedGame, let e = store.engine {
            return replaced(e.state.player.name, week: e.state.week, companies: e.state.liveCompanies.count)
        }
        if let s = summary { return replaced(s.playerName, week: s.week, companies: s.companies) }
        return "The saved game that could not be opened will be replaced."
    }

    private func replaced(_ name: String, week: Int, companies: Int) -> String {
        "\(name)'s game (week \(week + 1), \(companies) \(companies == 1 ? "company" : "companies")) will be replaced."
    }

    private var phaseTransition: AnyTransition {
        motion.reduceMotion
            ? .opacity
            : .asymmetric(insertion: .opacity.combined(with: .offset(y: 24)).combined(with: .scale(scale: 0.96)), removal: .opacity)
    }

    private var rise: AnyTransition {
        motion.reduceMotion ? .opacity : .opacity.combined(with: .offset(y: MB.Space.stageFoot))
    }

    private func go(_ next: Flow) {
        withAnimation(motion.reduceMotion ? MBMotion.fade : MBMotion.enter) { flow = next }
    }

    private func proceed(resume: Bool) {
        go(resume ? .home : .founder)
        if resume { Task { await store.loadCurrent() } }
    }

    private func startNew() {
        go(Terms.accepted ? .founder : .terms)
    }

    private func close(_ event: StartEvent, opening destination: AwayDestination? = nil) {
        withAnimation(MBMotion.resolved(.fade, motion)) { launch.note(event) }
        if let destination { store.open(destination) }
    }

    private func continueGame() {
        if loadedGame {
            close(.continued)
        } else if Terms.accepted {
            Task { await store.loadCurrent() }
        } else {
            continueAfterTerms = true
            go(.terms)
        }
    }

    private func askNewGame() {
        pending = PendingAction(
            title: "Start a new game?",
            message: replacedLine + " The copy before it is kept as a backup file, but the game will no longer open it.",
            button: "Start new game", alwaysAsk: true, run: {
                if loadedGame {
                    store.save(backup: true)
                    store.saveNow()
                }
                startNew()
            })
    }

    private func refreshSummary() {
        let s = store.currentSaveSummary()
        summary = s
        currency = s.flatMap { sum in
            Self.countryBook.first { $0.code == sum.countryCode }.map { Currency(country: $0, rates: ExchangeRates()) }
        }
    }

    var body: some View {
        ZStack {
            stage
            switch flow {
            case .home:
                EmptyView()
            case .terms:
                flowPage {
                    TermsView(onAccept: {
                        online.termsWereAccepted()
                        let resume = continueAfterTerms
                        continueAfterTerms = false
                        if online.mustSignInWithApple {
                            resumeAfterSignIn = resume
                            go(.signIn)
                        } else {
                            proceed(resume: resume)
                        }
                    })
                }
            case .signIn:
                flowPage {
                    AppleStartGate()
                        .onChange(of: online.mustSignInWithApple) { _, must in
                            if !must && flow == .signIn { proceed(resume: resumeAfterSignIn) }
                        }
                }
            case .founder:
                flowPage { FounderSetupScreen(onClose: { go(.home) }) }
            }
        }
        .opacity(cover)
        .allowsHitTesting(cover > 0.01)
        .task(id: store.isLoadingSave) { if !store.isLoadingSave { refreshSummary() } }
        .task(id: launch.loadCount) { await run() }
        .onChange(of: target, initial: true) { _, value in
            withAnimation(MBMotion.timed(.easeOut, MBMotion.short).speed(MBMotion.speed)) { fraction = max(fraction, value) }
        }
        .onChange(of: loadedGame, initial: true) { _, loaded in if loaded { store.prepareWelcomeBack() } }
        .onChange(of: leftHome) { _, left in
            if left && launch.menuOpen && loadedGame { close(.deepLink) }
        }
        .mbConfirm($pending)
        .mbSheet(isPresented: $showSettings, title: "Settings", detent: .page) { SettingsView(embedded: true) }
        .mbSheet(isPresented: $showWhatsNew, title: "What's new", detent: .page) { WhatsNewHistory() }
    }

    private func flowPage<Page: View>(@ViewBuilder _ page: () -> Page) -> some View {
        ZStack {
            MB.ground.ignoresSafeArea()
            page()
        }
        .transition(phaseTransition)
    }

    private var stage: some View {
        ZStack {
            MB.groundDeep.ignoresSafeArea()
            LoadingBackdrop(playing: playsVideo, menuReady: settled)
            GeometryReader { (geo: GeometryProxy) in column(geo) }
            if !settled {
                LaunchFoot(fraction: fraction)
                    .transition(.opacity)
                    .accessibilityHidden(true)
            }
        }
        .accessibilityHidden(true, isEnabled: flow != .home)
    }

    private func column(_ geo: GeometryProxy) -> some View {
        let full: CGFloat = geo.size.height + geo.safeAreaInsets.top + geo.safeAreaInsets.bottom
        let short: Bool = full < Self.shortScreen
        let mark: CGFloat = settled && short ? 72 : 96
        let loadingTop: CGFloat = max(0, full * MarkPosition.centreY - logoHeight / 2 - geo.safeAreaInsets.top)
        let menuTop: CGFloat = short ? MB.Space.s : max(MB.Space.l, full * 0.14 - geo.safeAreaInsets.top)
        return ScrollView {
            VStack(spacing: MB.Space.l) {
                logo(mark)
                    .padding(.top, settled ? menuTop : loadingTop)
                    .transaction(value: settled) { (t: inout Transaction) in if motion.reduceMotion { t.animation = nil } }
                if settled {
                    Spacer(minLength: 0)
                    menu.transition(rise)
                }
            }
            .padding(.horizontal, MB.Space.l)
            .padding(.bottom, MB.Space.l)
            .frame(maxWidth: Self.columnWidth)
            .frame(maxWidth: .infinity, minHeight: geo.size.height, alignment: .top)
        }
        .scrollBounceBehavior(.basedOnSize)
        .scrollIndicators(.hidden)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if settled && type.isAccessibilitySize && !failed {
                mainButton
                    .padding(.horizontal, MB.Space.l)
                    .padding(.vertical, MB.Space.s)
                    .frame(maxWidth: Self.columnWidth)
                    .frame(maxWidth: .infinity)
                    .background(MB.groundDeep.opacity(0.92))
            }
        }
    }

    private var failed: Bool { store.loadProblem != nil && !loadedGame }

    @ViewBuilder private var mainButton: some View {
        if hasSave {
            Button("Continue") { continueGame() }
                .buttonStyle(MBGoldButtonStyle())
                .accessibilityIdentifier("start-continue")
        } else {
            Button("Start") { startNew() }
                .buttonStyle(MBGoldButtonStyle())
                .accessibilityIdentifier("start-new")
        }
    }

    private func logo(_ size: CGFloat) -> some View {
        VStack(spacing: MB.Space.m) {
            MBSVGShape(svg: MBGlyph.ledgerMark)
                .trim(from: 0, to: drawn)
                .stroke(MB.brassHi, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                .frame(width: size, height: size)
            Text("Ledger").mbText(.momentTitle, color: MB.ink)
        }
        .onGeometryChange(for: CGFloat.self) { (g: GeometryProxy) -> CGFloat in g.size.height } action: { (h: CGFloat) in if !settled { logoHeight = h } }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(settled ? "Ledger" : "Loading your game")
        .accessibilityAddTraits(.isHeader)
    }

    private var menu: some View {
        VStack(spacing: MB.Space.m) {
            if let problem = store.loadProblem, !loadedGame {
                MBEmptyState.error(title: "Your save could not be opened. " + problem, retry: {
                    Task { await store.loadCurrent(); refreshSummary() }
                })
                Button("New game") { askNewGame() }
                    .buttonStyle(MBSecondaryButtonStyle(size: .regular))
                    .accessibilityIdentifier("start-new")
                StartTiles(tiles: [settingsTile])
            } else if hasSave {
                if loadedGame, let away = store.awayReport, let money = store.engine?.homeCurrency {
                    StartAwayCard(summary: away, currency: money, onOpen: { (destination: AwayDestination) in close(.continued, opening: destination) })
                        .transition(rise)
                }
                if let player = player { StartPlayerCard(player: player) }
                if !type.isAccessibilitySize { mainButton }
                StartTiles(tiles: [
                    StartTile(id: "start-whats-new", title: "What's new", icon: .star, action: { showWhatsNew = true }),
                    settingsTile,
                    StartTile(id: "start-new", title: "New game", icon: .plus, action: { askNewGame() })
                ])
            } else {
                Text("A business tycoon game, played one day at a time.")
                    .mbText(.body, color: MB.inkSoft)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, MB.Space.l)
                if !type.isAccessibilitySize { mainButton }
                StartTiles(tiles: [settingsTile])
            }
        }
        .animation(MBMotion.resolved(.enter, motion), value: store.awayReport)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("start-menu")
    }

    private var settingsTile: StartTile {
        StartTile(id: "start-settings", title: "Settings", icon: .settings, action: { showSettings = true })
    }

    private var player: StartPlayer? {
        if loadedGame, let e = store.engine { return StartPlayer.make(e, name: ProfileLocal.shared.shown(e.state.player.name)) }
        guard let s = summary else { return nil }
        return StartPlayer.make(s, currency: currency)
    }

    private func arrived() {
        Perf.launchEnded()
        if !store.hasSavedGame { Analytics.shared.funnel(.funnelStart) }
    }

    private func run() async {
        let state = LaunchState.shared
        if state.phase == .done && !store.isLoadingSave {
            cover = 1
            drawn = 1
            settled = true
            MBSound.preload()
            return
        }
        state.phase = .drawing
        Perf.launchStep("first view")
        flow = .home
        cover = 1
        drawn = 0
        settled = false
        finishing = false
        timedOut = false
        if motion.reduceMotion {
            drawn = 1
        } else {
            withAnimation(MBMotion.timed(.easeOut, MBMotion.short).speed(MBMotion.speed)) { drawn = 1 }
        }
        await MBMotion.sleep(motion.reduceMotion ? 0.05 : 0.3)
        state.phase = .holding
        Perf.launchStep("drawn, save \(store.isLoadingSave ? "loading" : "ready"), online \(onlineReady ? "ready" : "waiting")")
        var waited = 0.0
        while store.isLoadingSave || !onlineReady {
            await MBMotion.sleep(0.05)
            if Task.isCancelled { return }
            waited += 0.05
            if waited >= waitLimit { timedOut = true }
        }
        finishing = true
        Perf.launchStep("save and online done")
        await MBMotion.sleep(0.2)
        state.phase = .revealing
        if state.menuOpen || !loadedGame {
            if !loadedGame { arrived() }
            withAnimation(MBMotion.resolved(motion.reduceMotion ? .fade : .enter, motion)) { settled = true }
            Perf.startMenuShown()
        } else {
            withAnimation(MBMotion.timed(.easeOut, MBMotion.short).speed(MBMotion.speed)) { cover = 0 }
        }
        await MBMotion.sleep(0.3)
        state.phase = .done
        state.playedThisProcess = true
        MBSound.preload()
        await MBMotion.sleep(0.3)
        state.arrivalPending = false
    }
}
