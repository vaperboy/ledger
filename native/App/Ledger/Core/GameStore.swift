import SwiftUI
import Observation
import GameCore
import Property
import Countries
import Finance
import Businesses
import Investments
import Events
import SaveSystem
import Simulation
import UIKit

enum AppTab: String, Hashable, CaseIterable, Identifiable {
    case custom, group, company, build, phone
    var id: String { rawValue }
    var title: String { switch self { case .company: return "Home"; case .build: return "Map"; case .custom: return "Store"; case .group: return "Group"; case .phone: return "Phone" } }
    var mbIcon: MBIcon {
        switch self { case .custom: return .store; case .group: return .group; case .company: return .home; case .build: return .worldMap; case .phone: return .phone }
    }
    var feature: LevelFeature? {
        switch self {
        case .company, .build: return nil
        case .custom: return .store
        case .group: return .group
        case .phone: return .phone
        }
    }
    static let launch: AppTab = .company
    static func from(raw: String) -> AppTab { AppTab(rawValue: raw) ?? .launch }
}

enum AppRequest: Equatable {
    case message(Int)
    case bank(BankRequest)
    case market(companyID: Int)
    case marketTab(MarketUI.Tab)
    case marketEquipment(companyID: Int, equipmentID: String)
    case airStay(companyID: Int)
    case airStayListing(String)
    case airStayLetting(Int)
    case groupGoals
    case atlas(companyID: Int)
    case ventures
    case friends
    case friendRace
    case newsPlayers
    case newsWeather
    case auctionListing(String)
    case goals(tab: GoalsTab, focus: String?)
    case world(WorldSection)
    case stats
    case marketHomes
    case marketLook(String)
    case marketMode(MarketMode)
    case privateOffers
    case reviews(companyID: Int)

    var servesCompany: Bool {
        switch self {
        case .airStay, .airStayListing, .airStayLetting, .bank: return true
        default: return false
        }
    }
}

struct OutcomeCapture {
    var lines: [String] = []
    var refused = false
    var told = false
}

@MainActor
@Observable
final class GameStore {
    @ObservationIgnored var onNewGame: (@MainActor () async -> Void)?
    let events = MBEventCenter()
    @ObservationIgnored var postedWeather: Set<String> = []
    @ObservationIgnored private var stayPayers: [String: Int] = [:]
    @ObservationIgnored var postedSerious: Set<Int> = []
    @ObservationIgnored var errorIsSave = false

    private(set) var hasEngine: Bool = false
    var engine: GameEngine? {
        didSet {
            if hasEngine != (engine != nil) { hasEngine = engine != nil }
            memoBox.removeAll(keepingCapacity: true)
            revision &+= 1
            if let e = engine, !isShowcase {
                Analytics.shared.tutorial(step: e.tutorialStep?.rawValue)
                ProfileStore.record(PlayerLevel.profile(of: e.state))
                SeasonModel.shared.activate(save: Self.saveID(e.state))
                if !AvatarModel.shared.hasKeptOutfits {
                    AvatarModel.shared.keepOutfits(level: e.playerLevel.level, rank: e.playerRank.index, badges: e.goalOutfits, worn: ProfileLocal.shared.avatar.outfit)
                }
            }
        }
    }
    @ObservationIgnored private var memoBox: [String: Any] = [:]
    @ObservationIgnored var keptSummaries: [String: Any] = [:]
    @ObservationIgnored var keptStamps: [String: String] = [:]
    @ObservationIgnored var preparing: [String: String] = [:]
    @ObservationIgnored var preparingGame: Int = 0
    var preparedSummaries: Int = 0
    func seedMemo(_ key: String, _ value: Any) { memoBox[key] = value }
    nonisolated static func saveID(_ s: GameState) -> String { "seed" + String(s.seed) }
    func memo<T>(_ key: String, _ compute: (GameEngine) -> T) -> T? {
        guard let e = engine else { return nil }
        if let held = memoBox[key], let v = held as? T { return v }
        let v: T = compute(e)
        memoBox[key] = v
        return v
    }
    var teamOverviewNow: TeamOverview? { memo("team") { $0.teamOverview() } }
    @ObservationIgnored var outcomeCapture: OutcomeCapture?
    var errorText: String?

    var isAdvancing = false
    var isDayTurning = false
    var dayReport: DayReportSummary?
    var lastDayReport: DayReportSummary?
    var leavingReportID: String?
    @ObservationIgnored var firstStepGoldWatch: ((FirstSteps.Step) -> Void)?
    var dayCover: DayCover?
    var awayReport: WelcomeBackSummary?
    var decisionQueue: [DecisionPopupItem] = [] { didSet { if decisionQueue != oldValue { events.questionsChanged() } } }
    var decisionTotal = 0
    var decisionAnswered: DecisionAnswered?
    @ObservationIgnored var decisionsBefore: Set<Int> = []
    @ObservationIgnored var dayClock: DayClock?
    private(set) var revision: Int = 0
    let dayTurn = MBDayTurn()
    @ObservationIgnored var ambient: MBAmbient?
    @ObservationIgnored var motion: MBMotionContext?
    @ObservationIgnored var turnPayload: DayTurnPayload?
    @ObservationIgnored var gameGeneration: Int = 0
    @ObservationIgnored var pendingHome: HomeSummary?
    @ObservationIgnored var turnTask: Task<Void, Never>?
    @ObservationIgnored var dayTaps = DayTapGuard()
    @ObservationIgnored var premiumOpen: Bool = false
    func openGoals(tab: GoalsTab? = nil, focus: String? = nil) {
        let request: AppRequest? = tab.map { (t: GoalsTab) -> AppRequest in AppRequest.goals(tab: t, focus: focus) }
        if path(for: self.tab).last == .app(.goals) { appRequest = request; return }
        openApp(.goals, request: request)
    }

    func openClaimableGoals() {
        guard let t = GoalsFeed.claimTarget(missions: missionsReady, claims: openGoalClaims) else {
            let climbing: Bool = engine.map { (e: GameEngine) -> Bool in PlayerGoals.currentLadderGoal(e.state) != nil } ?? false
            openGoals(tab: climbing ? .missions : nil)
            return
        }
        openGoals(tab: t.tab, focus: t.focus)
    }
    nonisolated static func calendarDay() -> Int { TrustedClock.today() }
    func scheduleReminders() -> [LocalAlert] {
        guard let e = engine else { return [] }
        let name: (Int) -> String = { (id: Int) -> String in
            e.state.companies.first(where: { $0.id == id })?.name ?? e.state.companies.first?.name ?? "Magnate"
        }
        let serious: PushPlanner.Waiting? = e.queuedEvents
            .first { $0.severity == .serious && $0.message.status == "open" && $0.message.isOwnerAddressed }
            .map { PushPlanner.Waiting(id: "ledger.serious", title: name($0.message.companyID), message: $0.message.id) }
        let pass: SeasonPass = SeasonModel.shared.pass
        let standing = PassStanding(season: pass.season, tier: pass.tier, ready: seasonRewardsReady())
        let save: String = Self.saveID(e.state) + "."
        let news: [PushPlanner.News] = e.awayNotices(pass: standing, today: Self.calendarDay()).compactMap { (n: AwayNotice) -> PushPlanner.News? in
            guard let category = PushCategory(rawValue: n.category.rawValue) else { return nil }
            return PushPlanner.News(category: category, page: n.page.rawValue, keys: n.keys.map { save + $0 }, title: n.title, body: n.body, urgent: n.urgent)
        }
        let input = PushPlanner.Input(now: Date(), calendar: .current, reminderHour: PushAlerts.reminderHour,
                                      enabled: Set(PushAlerts.enabledCategories), sentToday: PushAlerts.sentToday(),
                                      companyName: e.state.companies.first?.name ?? "Magnate", serious: serious,
                                      waiting: SessionHooks.reminders(e.state).map { PushPlanner.Waiting(id: $0.id, title: $0.title) },
                                      news: news, delivered: PushAlerts.newsDelivered(),
                                      facts: e.reminderFacts(), streakDays: StreakModel.shared.openedToday ? StreakModel.shared.streak.count : 0)
        let alerts: [LocalAlert] = PushPlanner.plan(input)
        Reminders.schedule(alerts)
        return alerts
    }
    static let leftAtKey = "ledger.leftAt"
    @ObservationIgnored var welcomeTask: Task<Void, Never>?
    let coldLeftAt: Double = UserDefaults.standard.double(forKey: "ledger.leftAt")
    func noteLeaving() {
        guard !LaunchState.shared.menuOpen else { return }
        whenIdle { [weak self] in
            guard let self, var e = self.engine else { return }
            e.markSeen()
            self.engine = e
            UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: GameStore.leftAtKey)
        }
    }
    private(set) var dayChip: DayChip?
    var seenMarks: UpdateMarks = UpdateMarks.load("seen") { didSet { memoBox = memoBox.filter { (e: (key: String, value: Any)) -> Bool in !e.key.hasPrefix("badges.") } } }
    @ObservationIgnored var pendingSeen: [String] = []
    @ObservationIgnored var seenFlushScheduled = false
    @ObservationIgnored var visitBaselines: [String: UpdateMarks] = [:]
    var visitFresh: [String: Set<String>] = [:]
    var workerPopup: WorkerPopupRef?
    var rewardReveal: RewardReveal?
    @ObservationIgnored var rewardQueue: [RewardReveal] = []
    private(set) var dailySheet: DailyDigest?

    var gameOverShown = false
    var gameOverPreview = false
    @ObservationIgnored var foundingTrade: String? = nil
    var tab: AppTab = AppTab.launch
    private(set) var previousTab: AppTab?
    @ObservationIgnored var holdsLeftPages = false
    @ObservationIgnored private var leftPages: Set<AppTab> = []
    func returnToPreviousTab() {
        guard let p = previousTab, p != tab else { return }
        selectTab(p, resetRoot: false)
    }
    private struct LastPush { var route: NavRoute; var at: Date }
    @ObservationIgnored private var lastPush: LastPush?
    @ObservationIgnored private let stackBoxes: [AppTab: TabStack] = TabStack.everyTab()
    private(set) var rootTokens: [AppTab: Int] = [:]
    private(set) var topTaps: [AppTab: Int] = [:]
    private(set) var tabRetaps: [AppTab: Int] = [:]
    private(set) var segmentRequest: SegmentRequest?
    @ObservationIgnored private var carriedSteps: CarriedSteps?
    @ObservationIgnored var moreOrigin: CompanyMoreOrigin?
    @ObservationIgnored var coveredCompanies: Set<Int> = []
    var dayMemory: [String: String] = [:]
    @ObservationIgnored private var appPages: [PhoneApp: [NavRoute]] = [:]
    private(set) var appRequest: AppRequest?
    var homesMarketStart: MarketHomesFilter?
    private(set) var loadProblem: String?
    private(set) var isLoadingSave: Bool = false

    private enum SwitchResult { case engine(GameEngine), refused(String) }
    private(set) var adminShown: Bool = false
    func noteAdmin(_ on: Bool) {
        if adminShown != on { adminShown = on }
    }
    private let writer: SaveWriter?

    let saves: SaveStore?
    @ObservationIgnored let talks = MBTalkArchive()
    private let isShowcase = ProcessInfo.processInfo.arguments.contains("-showcase")
    private static var showcaseTrades: [String] {
        let a: [String] = ProcessInfo.processInfo.arguments
        guard let i = a.firstIndex(of: "-showcase-trades"), i + 1 < a.count else { return [] }
        return a[i + 1].split(separator: ",").map { String($0) }
    }
    private static var showcaseLevel: Int? {
        let a: [String] = ProcessInfo.processInfo.arguments
        guard let i = a.firstIndex(of: "-showcase-level"), i + 1 < a.count else { return nil }
        return Int(a[i + 1])
    }
    private static func has(_ flag: String) -> Bool { ProcessInfo.processInfo.arguments.contains(flag) }
    private static var buildStamp: Int {
        guard let attrs = try? FileManager.default.attributesOfItem(atPath: Bundle.main.executablePath ?? ""), let date = attrs[.modificationDate] as? Date else { return 0 }
        return Int(date.timeIntervalSince1970)
    }
    private static var showcaseKey: String {
        "sc-r\(has("-showcase-rich") ? 1 : 0)-b\(has("-showcase-board") ? 1 : 0)-e\(has("-showcase-empire") ? 1 : 0)-t\(showcaseTrades.joined(separator: "_"))-\(buildStamp)"
    }
    private static var showcaseCache: SaveStore? {
        try? SaveStore(directory: FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Ledger/ShowcaseCache", isDirectory: true))
    }

    private static func makeShowcase() -> GameEngine? {
        guard var e = buildShowcase() else { return nil }
        if has("-showcase-unlock-all") { e.update { s, _, _ in FeatureUnlocks.setAllOpen(&s, true) } }
        return e
    }

    private static func buildShowcase() -> GameEngine? {
        if has("-showcase-new") { return try? GameEngine.newGame(countryCode: "UK", playerName: "Alex", seed: 7, story: .fresh, tradeID: "cafe") }
        if !has("-showcase-fresh"), let cache = showcaseCache, cache.hasSave(slot: showcaseKey), let state = try? cache.load(slot: showcaseKey),
           let (data, events, marketing) = try? GameEngine.loadResources() {
            var e = GameEngine(state: state, data: data, events: events, marketing: marketing)
            if e.state.rest["dayHist"] == nil { e.recordDay() }
            e.stockGovernmentMachineShop()
            if let level = showcaseLevel { e.setShowcaseLevel(level) }
            return e
        }
        guard var e = try? GameEngine.showcase(wealthy: has("-showcase-rich"), board: has("-showcase-board"), extraTrades: showcaseTrades) else { return nil }
        if has("-showcase-empire") {
            e.setShowcaseLevel(max(showcaseLevel ?? 25, 20))
            _ = e.addShowcaseEmpire()
        }
        if let cache = showcaseCache { try? cache.save(e.state, slot: showcaseKey, summary: cache.summary(of: e.state, trades: e.data.catalog)) }
        if let level = showcaseLevel { e.setShowcaseLevel(level) }
        return e
    }

    init(saveFolder: URL? = nil) {
        let folder: String = TestHooks.shared.keepSaves ? "Ledger/TourSaves" : "Ledger/Saves"
        let base: URL = saveFolder ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent(folder, isDirectory: true)
        if TestHooks.shared.keepSaves, ProcessInfo.processInfo.arguments.contains("-ui-fresh-saves") { try? FileManager.default.removeItem(at: base) }
        let store: SaveStore? = try? SaveStore(directory: base)
        saves = store
        writer = store.map { SaveWriter(store: $0) }
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-seedSave"), !isShowcase, let saves, let e = try? GameEngine.showcase(wealthy: true) {
            try? saves.save(e.state, summary: saves.summary(of: e.state, trades: e.data.catalog))
        }
        #endif
        if isShowcase, !Self.has("-showcase-no-game"), let e = Self.makeShowcase() { engine = e; hasEngine = true }
        else if let saves, saves.hasSave() { isLoadingSave = true }
        writer?.onFailure = { [weak self] (message: String) -> Void in self?.errorIsSave = true; self?.errorText = message }
        ConfirmThreshold.delegated = { [weak self] () -> (limit: Double, rate: Double) in self?.engine?.delegatedSpendLimit() ?? (limit: 0, rate: 0) }
        StoreSession.shared.moneyPrizeHandler = { [weak self] (amount: Int, id: String) -> Void in self?.whenIdle { self?.claimBoxMoney(amount, claimID: id) } }
        StoreSession.shared.moneyPackHandler = { [weak self] (pack: String, id: String) -> Double? in
            guard let self else { return nil }
            if self.isAdvancing { self.whenIdle { _ = self.claimMoneyPack(pack, claimID: id) }; return 0 }
            return self.claimMoneyPack(pack, claimID: id)
        }
        StoreSession.shared.purse = { [weak self] () -> AuctionPurse? in
            guard let e = self?.engine else { return nil }
            let cur: Currency = e.homeCurrency
            return AuctionPurse(cash: e.auctionBalance, priceLevel: e.auctionPriceLevel, format: { (n: Int) -> String in cur.amount(Double(n) * cur.rate) })
        }
        StoreSession.shared.cashText = { [weak self] (amount: Int) -> String in self?.engine?.boxCashText(amount) ?? String(amount) }
        StoreSession.shared.cashHandler = { [weak self] (amount: Int, id: String, label: String) -> Void in self?.whenIdle { self?.settleAuctionCash(amount, claimID: id, label: label) } }
        StoreSession.shared.holdHandler = { [weak self] (units: Int) -> Void in self?.whenIdle { self?.holdAuctionBids(units) } }
        StoreSession.shared.adminHandler = { [weak self] (on: Bool) -> Void in self?.whenIdle { self?.applyAdminLevels(on) } }
        StoreSession.shared.grantHandler = { [weak self] (reward: ServerGiftReward) -> Void in self?.showRewards("Sent to you", reward.unlockables) }
        StoreSession.shared.grantNoteHandler = { [weak self] (note: String) -> Void in self?.whenIdle { self?.addTeamNote(note) } }
        StoreSession.shared.rewardHandler = { [weak self] (reward: AccountReward, done: @escaping (RewardGrant?) -> Void) -> Void in
            self?.whenIdle { done(self?.act({ (e: inout GameEngine) -> RewardGrant? in e.pay(reward) }) ?? nil) }
        }
        StoreSession.shared.lootHandler = { [weak self] (id: String) -> Void in
            if let found = Unlockable(itemID: id) { self?.showRewards("Mission find", [found]) }
            else { self?.tell("Mission find", "You found a new look with your mission reward. Wear it in Customise.", tone: "good") }
        }
    }

    func holdAuctionBids(_ units: Int) {
        guard let e = engine, e.auctionHeld != max(0, units) else { return }
        act({ $0.syncAuctionHold(units) })
    }

    func settleAuctionCash(_ amount: Int, claimID: String, label: String) {
        act({ $0.settleAuctionCash(amount, claimID: claimID, label: label) })
    }

    func claimBoxMoney(_ amount: Int, claimID: String) {
        guard let paid = act({ $0.claimBoxMoney(amount, claimID: claimID) }) ?? nil, paid > 0 else { return }
        if let cur = engine?.homeCurrency { tell("Prize paid", "+" + cur.amount(paid) + " from your box.", tone: "good") }
    }

    var hasGame: Bool { engine != nil }
    var isShowcaseGame: Bool { isShowcase }

    func calmDown() {
        if var e = engine {
            _ = e.takeCelebrations()
            _ = e.takeJournal()
            engine = e
        }
        events.resetAll()
        rewardReveal = nil; rewardQueue = []; dailySheet = nil; dayChip = nil; decisionQueue = []
    }

    func debugCelebrate(_ c: Celebration) { postCelebrations([c]) }

    func debugAlert() -> Bool {
        guard let m = engine?.state.messages.last(where: { $0.isAlert }) else { return false }
        postSource(.message(m))
        return true
    }
    var hasSavedGame: Bool { saves?.hasSave() ?? false }

    func amount(_ v: Double) -> String { (engine?.homeCurrency.amount(v) ?? String(Int(saturating: v))) }
    func compact(_ v: Double) -> String { (engine?.homeCurrency.compact(v) ?? String(Int(saturating: v))) }
    func amount(_ v: Double, in co: Company) -> String { (engine?.currency(for: co).amount(v) ?? String(Int(saturating: v))) }
    func compact(_ v: Double, in co: Company) -> String { (engine?.currency(for: co).compact(v) ?? String(Int(saturating: v))) }

    func loadCurrent() async {
        guard let saves else { return }
        abandonDayTurn()
        isLoadingSave = true
        defer { isLoadingSave = false }
        await writer?.flush()
        let r: Result<GameEngine, Error> = await Task.detached(priority: .userInitiated) { Result { try GameStore.buildEngine(saves.load()) } }.value
        switch r {
        case .success(var e):
            if !isShowcase { ProfileStore.adopt(into: &e) }
            engine = e; talks.load(from: saves.directory); loadProblem = nil; resetNavigation(); restoreEvents()
        case .failure(let error):
            noteLoadFailure(error, saves: saves)
        }
    }

    func loadInitialSave() async {
        guard isLoadingSave, let saves else { isLoadingSave = false; return }
        let result: Result<GameEngine, Error> = await Task.detached(priority: .userInitiated) { () -> Result<GameEngine, Error> in
            Result {
                let state: GameState = try saves.load()
                let (data, events, marketing) = try GameEngine.loadResources()
                var e = GameEngine(state: state, data: data, events: events, marketing: marketing)
                if e.state.rest["dayHist"] == nil { e.recordDay() }
                e.stockGovernmentMachineShop()
                return e
            }
        }.value
        switch result {
        case .success(var e):
            if !isShowcase { ProfileStore.adopt(into: &e) }
            engine = e; talks.load(from: saves.directory); loadProblem = nil; resetNavigation(); restoreEvents()
        case .failure(let error):
            noteLoadFailure(error, saves: saves)
        }
        isLoadingSave = false
        WhatsNewCenter.shared.prepareAtLaunch(hasSave: hasSavedGame)
        syncPlayerCompanies()
        refreshPending(); syncAdminLevels(); syncMissions(); deliverTeamNotes()
    }

    private func noteLoadFailure(_ error: Error, saves: SaveStore) {
        let kept: Bool = saves.keepUnreadable()
        loadProblem = Self.describe(error) + (kept ? " A copy of your save was kept on this device." : "")
    }

    func currentSaveSummary() -> SaveSummary? {
        saves?.currentSummary()
    }

    nonisolated static func describe(_ error: Error) -> String {
        switch error {
        case SaveError.notAGameSave: return "The file is not a Magnate save."
        case SaveError.newerThanThisApp(let v): return "It was saved by a newer version of Magnate (save format \(v)). Update the app to open it."
        case SaveError.olderThanThisApp: return "This save is from an older version of Magnate and cannot be opened. Start a new game."
        case SaveError.unreadable(let why): return "The file is damaged: \(why)."
        case is DecodingError: return "The file is damaged and its contents could not be read."
        default: return error.localizedDescription
        }
    }

    private nonisolated static func buildEngine(_ state: GameState) throws -> GameEngine {
        let (data, events, marketing) = try GameEngine.loadResources()
        var e = GameEngine(state: state, data: data, events: events, marketing: marketing)
        if e.state.rest["dayHist"] == nil { e.recordDay() }
        e.stockGovernmentMachineShop()
        return e
    }

    private func start(with state: GameState) throws {
        var e = try Self.buildEngine(state)
        if !isShowcase { ProfileStore.adopt(into: &e) }
        engine = e
    }

    func save(backup: Bool = false) {
        guard !isShowcase || TestHooks.shared.keepSaves, let saves, let engine, let writer else { return }
        writer.schedule(engine.state, summary: saves.summary(of: engine.state, trades: engine.data.catalog), backup: backup)
        talks.save(to: saves.directory)
    }

    func saveNow() {
        save()
        writer?.flush()
    }

    func saveForBackground() {
        save()
        guard let writer else { return }
        var task: UIBackgroundTaskIdentifier = .invalid
        task = UIApplication.shared.beginBackgroundTask(withName: "ledger.save") { UIApplication.shared.endBackgroundTask(task); task = .invalid }
        let span = Perf.begin(.saveFlush)
        writer.flushInBackground { Perf.end(.saveFlush, span); if task != .invalid { UIApplication.shared.endBackgroundTask(task); task = .invalid } }
    }

    @discardableResult
    func newGame(name: String, countryCode: String, story: LifeStory = .loan, cityID: String? = nil, ambition: String? = nil, tradeID: String? = nil, companyName: String? = nil, channel: SalesChannel? = nil) async -> Bool {
        abandonDayTurn()
        RememberedDetails.clearAll()
        let r: Result<GameEngine, Error> = await Task.detached(priority: .userInitiated) {
            Result { try GameEngine.newGame(countryCode: countryCode, playerName: name, cityID: cityID, story: story, ambition: ambition, tradeID: tradeID, companyName: companyName, tutorial: true, channel: channel) }
        }.value
        switch r {
        case .success(var e):
            ProfileStore.adopt(into: &e)
            if let old = engine, !isShowcase { SeasonModel.shared.succeed(save: Self.saveID(old.state), with: Self.saveID(e.state)) }
            engine = e
            loadProblem = nil
            resetNavigation()
            restoreEvents()
            LaunchState.shared.note(.newGame)
            save()
            refreshPending()
            if let onNewGame { await onNewGame() }
            return true
        case .failure(let error):
            errorIsSave = false; errorText = "Could not start a game: \(error)"
            return false
        }
    }

    func restartAfterBankruptcy() async {
        guard let old = engine, old.state.isGameOver || gameOverPreview || TestHooks.shared.showGameOver else { return }
        abandonDayTurn()
        RememberedDetails.clearAll()
        let r: Result<GameEngine, Error> = await Task.detached(priority: .userInitiated) { Result { try BankruptcyRestart.restart(from: old) } }.value
        switch r {
        case .success(var e):
            ProfileStore.adopt(into: &e)
            SeasonModel.shared.succeed(save: Self.saveID(old.state), with: Self.saveID(e.state))
            gameOverShown = false
            gameOverPreview = false
            TestHooks.shared.showGameOver = false
            events.resetAll()
            engine = e
            loadProblem = nil
            resetNavigation()
            restoreEvents()
            save()
            refreshPending()
        case .failure(let error):
            errorIsSave = false; errorText = "Could not start over: \(error)"
        }
    }

    func restoreBackup(text: String) async -> String? {
        guard let saves else { return "Saving is not available." }
        abandonDayTurn()
        isLoadingSave = true
        defer { isLoadingSave = false }
        if engine != nil { save() }
        await writer?.flush()
        let current: GameState? = engine?.state
        let r: SwitchResult = await Task.detached(priority: .userInitiated) { () -> SwitchResult in
            do {
                let state: GameState = try saves.importLegacy(text: text)
                let id: String = GameStore.saveID(state)
                var here: GameState? = current
                if here == nil, saves.hasSave() { here = try? saves.load() }
                if let here, GameStore.saveID(here) == id {
                    guard (state.week, state.day) > (here.week, here.day) else { return .refused("This phone already has this career at the same point or later.") }
                }
                return .engine(try GameStore.buildEngine(state))
            } catch { return .refused("That backup could not be restored. " + GameStore.describe(error)) }
        }.value
        switch r {
        case .engine(var e):
            if !isShowcase { ProfileStore.adopt(into: &e) }
            engine = e; loadProblem = nil; resetNavigation(); restoreEvents(); save()
            refreshPending()
            return nil
        case .refused(let text):
            return text
        }
    }

    func keepThisGameAside() -> Bool {
        guard let saves else { return false }
        saveNow()
        do {
            _ = try saves.keepCurrentAside(tag: "phone")
            return true
        } catch { return false }
    }

    func keepAside(accountGame text: String) -> Bool {
        guard let saves else { return false }
        return (try? saves.keepAside(text: text, tag: "account")) != nil
    }

    func quitToMenu() async {
        abandonDayTurn()
        save()
        await writer?.flush()
        resetNavigation(); events.resetAll(); gameOverShown = false; gameOverPreview = false; engine = nil
    }

    @ObservationIgnored var idleWork: [() -> Void] = []
    @ObservationIgnored private var dayTask: UIBackgroundTaskIdentifier = .invalid

    func whenIdle(_ work: @escaping () -> Void) {
        if isAdvancing { idleWork.append(work) } else { work() }
    }

    func nextDay() {
        guard !isAdvancing, !isDayTurning, !nextDayShut, engine != nil else { return }
        if let hold = dayHold {
            pointAt(hold)
            return
        }
        guard let start = engine else { return }
        decisionsBefore = Set(start.openDecisions.map(\.id))
        startDayClock(start)
        isAdvancing = true
        beginDayTurn()
        seedUpdateMarks()
        let span = Perf.begin(.dayAdvance)
        let paysDrops: Bool = !StoreSession.shared.isServerBacked
        dayTask = UIApplication.shared.beginBackgroundTask(withName: "ledger.day") { [weak self] in self?.endDayTask() }
        let generation: Int = gameGeneration
        let local: HomeLocal = HomeLocal.current(start)
        let seasonReady: Int = seasonRewardsReady()
        Task { @MainActor [weak self] in
            let payload: DayTurnPayload = await Task.detached(priority: .userInitiated) {
                DayTurnPayload.make(DayCompute.run(start, paysDrops: paysDrops), local: local, seasonReady: seasonReady)
            }.value
            guard let self else { return }
            defer { self.endDayTask() }
            guard generation == self.gameGeneration else { return }
            self.dayClockComputed()
            self.arrive(payload)
            DispatchQueue.main.async { Perf.end(.dayAdvance, span) }
        }
    }

    private func endDayTask() {
        guard dayTask != .invalid else { return }
        UIApplication.shared.endBackgroundTask(dayTask)
        dayTask = .invalid
    }



    func applyDay(_ r: DayResult) {
        let span = Perf.begin(.dayApply)
        defer { Perf.end(.dayApply, span) }
        let wasTutorial: Bool = tutorialActive
        let before: GameState? = engine?.state
        engine = r.engine
        if let before { payFirstStepGold(since: before) }
        if wasTutorial { noteTutorialDone() }
        SeasonModel.shared.observe(r.engine.state)
        StoreSession.shared.receiveLevel(r.engine.playerLevel.level)
        drainJournal(.day, netWorthBefore: r.nwBefore ?? 0)
        postUnlocks()
        if UIApplication.shared.applicationState == .background { saveForBackground() } else if r.outcome.completedWeek { save(backup: r.engine.state.week % 4 == 0) } else { save() }
        let split = DayReportSummary.split(r.celebrations)
        postCelebrations(split.featured)
        split.listed.forEach { settleCelebration($0) }
        postWeatherWarnings()
        refreshCashStage(posting: true)
        Task { @MainActor in
            await JointVentureCoordinator.shared.sync(self)
            AssociationStore.shared.syncMembers(self)
        }
        syncMissions()
    }

    func refreshPending() {
        guard var e = engine, !isAdvancing else { return }
        let taken: [Celebration] = e.takeCelebrations()
        if !taken.isEmpty {
            engine = e
            save()
            postCelebrations(taken)
        }
        postUnlocks()
    }

    func weekClosed(ads: AdCoordinator?) {
        guard let e = engine, let week = e.latestReport(.week) else { return }
        notificationsWaiting = true
        ratingWaiting = week.group.pnl.netProfit > 0
        let m4: Bool = PlayerGoals.ladder(e.state)?.first(where: { (g: PlayerGoals.LadderGoal) -> Bool in g.id == "M4" })?.done ?? true
        let serious: Bool = e.hasOpenSeriousEvent
        let number: Int = e.state.week
        Task { await ads?.weekReportContinued(reportWeek: number, m4Done: m4, seriousEventOpen: serious) }
    }

    @ObservationIgnored private var ratingWaiting = false

    private var calmMoment: Bool { !LaunchState.shared.menuOpen && !popupOpen && events.stage == nil && rewardReveal == nil && rewardQueue.isEmpty }

    @ObservationIgnored private var notificationsWaiting = false
    var reminderPromptOpen = false

    func noteFirstDays() {
        if engine?.readyToAskForReminders == true { notificationsWaiting = true }
    }

    func requestRatingIfDue() {
        if ratingWaiting, calmMoment, let e = engine {
            ratingWaiting = false
            let key = "ratingAskedVersion"
            let version: String = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"
            if RatingRequest.allowed, RatingPrompt.isDue(week: e.state.week, day: e.state.day, gameOver: e.state.isGameOver, version: version,
                                                         lastAskedVersion: UserDefaults.standard.string(forKey: key)), RatingRequest.ask() {
                UserDefaults.standard.set(version, forKey: key)
                return
            }
        }
        if notificationsWaiting, !ratingWaiting, calmMoment {
            notificationsWaiting = false
            if Reminders.needsAsk {
                Reminders.markAsked()
                reminderPromptOpen = true
            }
        }
    }

    func commit(_ next: GameEngine) {
        guard !isAdvancing, let old = engine, next.state != old.state else { return }
        var e = next
        let taken: [Celebration] = e.takeCelebrations()
        let before: Double = old.dayHistory.netWorth.last ?? 0
        engine = e
        drainJournal(.action, netWorthBefore: before)
        postUnlocks()
        save()
        SeasonModel.shared.observe(e.state)
        StoreSession.shared.receiveLevel(e.playerLevel.level)
        postCelebrations(taken)
        refreshCashStage(posting: true)
    }

    @discardableResult
    func act<T>(_ body: (inout GameEngine) -> T) -> T? {
        guard !isAdvancing else { Perf.event(.actRefused); return nil }
        guard var e = engine else { return nil }
        let r = body(&e)
        commit(e)
        return r
    }

    func answer(_ message: Message, option: Int) {
        answer(messageID: message.id, option: option)
    }

    @discardableResult
    func answer(messageID: Int, option: Int) -> Bool {
        let done: Bool = act { $0.answer(messageID: messageID, option: option) } ?? false
        if done { Analytics.shared.track(.decisionAnswered) }
        return done
    }

    @discardableResult
    func answerDecision(messageID: Int, option: Int) -> DecisionAnswer? {
        if openLateContract(messageID: messageID, option: option) { return nil }
        let result: DecisionAnswer? = act { (g: inout GameEngine) -> DecisionAnswer in g.answerDecision(messageID: messageID, option: option) }
        if result?.applied == true { Analytics.shared.track(.decisionAnswered) }
        return result
    }

    func openLateContract(messageID: Int, option: Int) -> Bool {
        guard option == 0, let message = engine?.state.messages.first(where: { $0.id == messageID }), message.actionID == ContractPayments.lateAction else { return false }
        let contractID: Int = message.value("data")["id"].int
        decisionQueue = []
        push(.contract(contractID))
        return true
    }

    func markRead(_ id: Int) {
        whenIdle { [weak self] in
            guard let self, var e = self.engine, e.state.messages.contains(where: { $0.id == id && !$0.isRead }) else { return }
            e.markMessageRead(id)
            self.engine = e
        }
    }

    @discardableResult
    func settle(_ result: SettingResult?, _ done: String, same: String = "Already set.", tone: String = "n") -> Bool {
        switch result {
        case .applied?: show(done, tone: tone); return true
        case .unchanged?: show(same, tone: "n"); return true
        case .refused(let why)?: MBHaptics.play(.refuse); show(why, tone: "warn"); return false
        case nil: return false
        }
    }

    @discardableResult
    func change(_ body: (inout GameEngine) -> SettingResult) -> Bool {
        let result: SettingResult? = act(body)
        guard case .refused? = result else { return result != nil }
        return settle(result, "")
    }

    func saved(_ what: String) { show("Saved: \(what)", tone: "n") }

    func show(_ text: String, tone: String = "n") {
        switch tone {
        case "bad", "warn":
            tell("", text, tone: tone)
        default:
            outcomeCapture?.lines.append(text)
            if outcomeCapture == nil {
                var e = MBEvent.toast(text, tone: MBEvent.Tone(store: tone))
                e.row = .playerNotice
                post(e)
            }
        }
    }

    func tell(_ title: String, _ text: String, tone: String = "n") {
        outcomeCapture?.refused = true
        var e = MBEvent.toast(text, title: title, tone: MBEvent.Tone(store: tone))
        e.row = tone == "bad" || tone == "warn" ? .actionRefused : .playerNotice
        post(e)
    }

    func lockedText(_ feature: LevelFeature?, _ reason: String) -> String {
        guard let f = feature, let item = engine?.unlockRoadmap().first(where: { (i: UnlockRoadmapItem) -> Bool in i.id == "gate." + f.rawValue }), !item.detail.isEmpty else { return reason }
        return (reason == LevelGates.lockLine(f) ? LevelGates.explained(f) : reason) + "\n" + item.detail
    }

    func tellLocked(_ app: PhoneApp, reason: String) {
        postSource(.locked(title: app.title + " is locked", text: lockedText(app.feature, reason)))
    }

    func tabVisibility(_ t: AppTab) -> GateVisibility {
        guard let e = engine, let f = t.feature, !(t == .phone && AdminAccess.isAdmin) else { return .open }
        return FeatureUnlocks.launcherVisibility(f, e.state)
    }

    var shownTabs: [AppTab] { AppTab.allCases.filter { (t: AppTab) -> Bool in tabVisibility(t) != .hidden } }

    func tabLockReason(_ t: AppTab) -> String? {
        guard tabVisibility(t) != .open, let f = t.feature else { return nil }
        return LevelGates.lockLine(f)
    }

    func tellTabLocked(_ t: AppTab, reason: String) {
        postSource(.locked(title: t.title + " is locked", text: lockedText(t.feature, reason)))
    }

    func outcome(chosen: String, result: String, link: DecisionLink? = nil) {
        let c: String = chosen
        let r: String = result
        outcomeCapture?.told = true
        if r.isEmpty { return }
        events.post(.toast(r.components(separatedBy: "\n").first ?? r, title: c, tone: .neutral, link: link?.route))
    }

    func runConfirmed(_ action: PendingAction) {
        let outer: OutcomeCapture? = outcomeCapture
        outcomeCapture = OutcomeCapture()
        action.run()
        let c: OutcomeCapture = outcomeCapture ?? OutcomeCapture()
        outcomeCapture = outer
        guard !c.refused, !c.told, !action.waitsForAnswer else { return }
        outcome(chosen: action.button, result: c.lines.joined(separator: "\n"))
    }

    func go(popup action: Suggestion.Action) {
        if case .openMessage(let id) = action { MBHaptics.play(.tick); openMessage(id) } else { go(action) }
    }

    func path(for tab: AppTab) -> [NavRoute] { stackBoxes[tab]?.routes ?? [] }
    func isOnTop(_ route: NavRoute) -> Bool { stackBoxes.values.contains { (box: TabStack) -> Bool in box.routes.last == route } }
    var phonePath: [NavRoute] { path(for: .phone) }
    var customPath: [NavRoute] { path(for: .custom) }
    func depth(_ tab: AppTab) -> Int { path(for: tab).count }
    func rootToken(_ tab: AppTab) -> Int { rootTokens[tab] ?? 0 }
    func topTap(_ tab: AppTab) -> Int { topTaps[tab] ?? 0 }
    func retap(_ tab: AppTab) -> Int { tabRetaps[tab] ?? 0 }

    func setPath(_ new: [NavRoute], for tab: AppTab) {
        let old = path(for: tab)
        var next = new
        if new.count == old.count + 1, let last = new.last { next = Self.pushed(old, last) }
        guard next != old else { return }
        setStack(tab, next)
    }

    func pushIsRepeat(_ route: NavRoute, now: Date = Date()) -> Bool {
        guard let last = lastPush else { return false }
        let age: TimeInterval = now.timeIntervalSince(last.at)
        if last.route == route { return age < 0.4 }
        return route.opensApp && last.route.opensApp && age < Self.appOpenSettle
    }

    static let appOpenSettle: TimeInterval = 0.6

    static func pushed(_ old: [NavRoute], _ route: NavRoute) -> [NavRoute] {
        if case .companyPart(let id, let section, let part) = route, section == .operations, let ops = OpsPart(rawValue: part) {
            return collapse(collapse(old, pushing: .companyAt(id, .operations)), pushing: .ops(id, ops.rawValue))
        }
        return collapse(old, pushing: route)
    }

    static func switchesInPlace(_ top: NavRoute, to route: NavRoute) -> Bool {
        guard top.isCompanyPage, top.key == route.key else { return false }
        switch route {
        case .companyAt(_, let section): return section.isCompanySegment
        case .companyPart(_, let section, let part): return section.isCompanySegment && !(section == .operations && OpsPart(rawValue: part) != nil)
        default: return false
        }
    }

    static func linksBackToACompanyUnder(_ old: [NavRoute], _ route: NavRoute) -> Bool {
        switch route {
        case .companyAt(_, let section) where section.isCompanySegment: break
        case .companyPart(_, let section, _) where section.isCompanySegment: break
        default: return false
        }
        guard let found = old.lastIndex(where: { (r: NavRoute) -> Bool in r.key == route.key }) else { return false }
        return found < old.count - 1
    }

    static func opsPage(over old: [NavRoute], _ route: NavRoute) -> [NavRoute]? {
        guard case .companyPart(let id, .operations, let part) = route, let ops = OpsPart(rawValue: part),
              let top = old.last, top.isCompanyPage, top.companyID == id else { return nil }
        return collapse(old, pushing: .ops(id, ops.rawValue))
    }

    static func stacked(_ old: [NavRoute], _ route: NavRoute) -> [NavRoute] {
        old.contains { (r: NavRoute) -> Bool in r.key == route.key } ? old + [route] : pushed(old, route)
    }

    static func collapse(_ old: [NavRoute], pushing route: NavRoute) -> [NavRoute] {
        var base = old
        if route.companyID != nil, base.last == .newCompany { base.removeLast() }
        if let i = base.lastIndex(where: { $0.key == route.key }) { return Array(base.prefix(i)) + [route] }
        return base + [route]
    }

    func push(_ route: NavRoute, here: Bool = false, hereWhenLocked: Bool = false, above: Bool = false, now: Date = Date()) {
        if pushIsRepeat(route, now: now) { return }
        if MBSheetWatch.shared.open > 0 {
            MBSheetWatch.shared.afterClose { [weak self] in self?.push(route, here: here, hereWhenLocked: hereWhenLocked, above: above) }
            return
        }
        lastPush = LastPush(route: route, at: now)
        carriedSteps = nil
        let natural: AppTab = route.homeTab
        if natural != tab, !(here || hereWhenLocked || route.opensBeforePhone), let reason = tabLockReason(natural) {
            MBHaptics.play(.refuse)
            tellTabLocked(natural, reason: reason)
            return
        }
        let old: [NavRoute] = path(for: tab)
        let covered: Bool = old.last?.companyID.map { (id: Int) -> Bool in coveredCompanies.contains(id) } ?? false
        if !covered, let top = old.last, Self.switchesInPlace(top, to: route) {
            segmentRequest = SegmentRequest(route: route, count: (segmentRequest?.count ?? 0) + 1)
            return
        }
        let next: [NavRoute] = above || Self.linksBackToACompanyUnder(old, route) ? Self.stacked(old, route) : (covered ? nil : Self.opsPage(over: old, route)) ?? Self.pushed(old, route)
        if next != old {
            ScreenOpenTimer.begin(route.key)
            setStack(tab, next)
        }
    }

    func escapeBack(shownPage: () -> Bool = { SwipeBackSteps.shared.leaveOne() }) {
        if shownPage() { return }
        let open: [NavRoute] = path(for: tab)
        if open.isEmpty { returnToPreviousTab() } else { setPath(Array(open.dropLast()), for: tab) }
    }

    private struct CarriedSteps { var companyID: Int; var steps: CompanyBackSteps }

    func switchCompany(to route: NavRoute, carrying steps: CompanyBackSteps) {
        replaceTop(with: route)
        if let id = route.companyID { carriedSteps = CarriedSteps(companyID: id, steps: steps.fromTheTop) }
    }

    func switchFromMore(to companyID: Int) {
        let t = tab
        var base = path(for: t)
        if case .companySettings? = base.last { base.removeLast() }
        let left: Int? = base.last?.companyID
        if left != nil { base.removeLast() }
        MBHaptics.play(.select)
        var route: NavRoute = .company(companyID)
        if let origin = moreOrigin, origin.companyID == left {
            route = CompanyDetailView.switched(to: companyID, segment: origin.stop.tab, salesPart: origin.stop.part)
            carriedSteps = CarriedSteps(companyID: companyID, steps: origin.steps.fromTheTop)
        }
        setStack(t, base + [route])
    }

    func takeCarriedSteps(for companyID: Int) -> CompanyBackSteps? {
        guard let carried = carriedSteps, carried.companyID == companyID else { return nil }
        carriedSteps = nil
        return carried.steps
    }

    func replaceTop(with route: NavRoute) {
        let t = tab
        var base = path(for: t)
        guard !base.isEmpty else { push(route); return }
        base.removeLast()
        if let i = base.lastIndex(where: { $0.key == route.key }) { base = Array(base.prefix(i)) }
        MBHaptics.play(.select)
        setStack(t, base + [route])
    }

    static func finished(_ old: [NavRoute], with route: NavRoute) -> [NavRoute] {
        var base = old
        while base.last?.isFlowStep == true { base.removeLast() }
        if let i = base.lastIndex(where: { $0.key == route.key }) { base = Array(base.prefix(i)) }
        return base + [route]
    }

    func replaceFlow(with route: NavRoute) {
        let t = tab
        let old = path(for: t)
        guard !old.isEmpty else { push(route); return }
        MBHaptics.play(.select)
        setStack(t, Self.finished(old, with: route))
    }

    func isBehind(_ route: NavRoute) -> Bool { path(for: tab).dropLast().contains { $0.key == route.key } }

    func openFromPlan(_ route: NavRoute) { push(route, above: isBehind(route)) }

    func openCompany(_ id: Int, section: CompanySection? = nil, part: String? = nil) {
        if section == .market { openMarket(companyID: id); return }
        if section == .customers { openReviews(companyID: id); return }
        if section == .growth { openGroupEntity(companyID: id); return }
        let route = NavRoute.make(id, section, part)
        let origin: AppTab = tab
        Task { @MainActor [weak self] in
            guard let self, self.tab == origin else { return }
            if Self.needsCompanyUnder(section, of: id, in: self.path(for: origin), on: origin) { self.push(.company(id)) }
            self.push(route)
        }
    }

    static func needsCompanyUnder(_ section: CompanySection?, of id: Int, in stack: [NavRoute], on tab: AppTab) -> Bool {
        guard tab == .company, let section, section != .setup, CompanyDetailView.isLeaf(section) else { return false }
        return !stack.contains { (r: NavRoute) -> Bool in r.key == NavRoute.company(id).key }
    }

    func openGroupEntity(companyID: Int, section: String = "expansion") {
        guard let e = engine else { return }
        let list: [GroupEntity] = GroupEntities.cached(self) ?? GroupEntities.build(e)
        guard let g = GroupEntities.find(list, companyID: companyID) else { openCompany(companyID); return }
        let s: GroupSection = GroupSection.from(key: section)
        MBHaptics.play(.tick)
        push(.entity(g.id, s))
    }

    func setPhonePath(_ new: [NavRoute]) { setPath(new, for: .phone) }
    func setCustomPath(_ new: [NavRoute]) { setPath(new, for: .custom) }

    private func setStack(_ tab: AppTab, _ next: [NavRoute]) {
        guard path(for: tab) != next else { return }
        MBInputGate.shared.lock()
        let forward: Bool = next.count >= path(for: tab).count
        NavMeter.begin(next.count > path(for: tab).count ? "push" : "pop")
        let still: Bool = MBMotionContext.shared.reduceMotion
        if forward, let top = next.last { MBZoomTaps.shared.claim(top, still: still) }
        var move = Transaction()
        move.disablesAnimations = still
        withTransaction(move) { stackBoxes[tab]?.routes = next }
    }

    private func clearStack(_ tab: AppTab) { setStack(tab, []) }

    func selectTab(_ t: AppTab, resetRoot: Bool = false) {
        if t != .group, let reason = tabLockReason(t) { MBHaptics.play(.refuse); tellTabLocked(t, reason: reason); return }
        if t == tab {
            tabRetaps[t] = retap(t) + 1
            if path(for: t).isEmpty { topTaps[t] = topTap(t) + 1 }
            popToRoot(t)
        } else {
            if resetRoot { popToRoot(t) }
            switchTab(t)
        }
        if appRequest != nil { appRequest = nil }
    }

    private func switchTab(_ t: AppTab) {
        previousTab = tab
        TabSwitchTimer.begin(t)
        tab = t
    }

    func popToRoot(_ t: AppTab) {
        let deep: Bool = !path(for: t).isEmpty
        if t == tab {
            clearStack(t)
            if deep && t == .group { rootTokens[t] = rootToken(t) + 1 }
        } else {
            var quiet = Transaction()
            quiet.disablesAnimations = true
            withTransaction(quiet) {
                clearStack(t)
                if deep || t == .group { rootTokens[t] = rootToken(t) + 1 }
            }
        }
        if appRequest != nil { appRequest = nil }
    }

    func clearLeftPages() {
        let left: Set<AppTab> = leftPages
        leftPages = []
        for t in left where t != tab && !path(for: t).isEmpty { popToRoot(t) }
    }

    private func keepAppPage(_ stack: [NavRoute]) {
        guard let start = stack.firstIndex(where: { $0.phoneApp != nil }), let app = stack[start].phoneApp else { return }
        let pages: [NavRoute] = Array(stack[start...])
        appPages[app] = pages.count > 1 ? pages : nil
    }

    func goPhoneHome() {
        guard tabLockReason(.phone) == nil else { return }
        keepAppPage(path(for: .phone))
        if tab != .phone { keepAppPage(path(for: tab)) }
        if tab != .phone {
            let left: AppTab = tab
            popToRoot(.phone)
            switchTab(.phone)
            leftPages.insert(left)
            if !holdsLeftPages { clearLeftPages() }
        } else {
            popToRoot(.phone)
        }
        if appRequest != nil { appRequest = nil }
    }

    func openApp(_ app: PhoneApp, tab: PhoneTab? = nil, request: AppRequest? = nil, above: Bool = false) {
        let forCompany: Bool = request?.servesCompany ?? false
        if !forCompany, !appOpen(app) {
            MBHaptics.play(.refuse)
            tellLocked(app, reason: app.feature.map { (f: LevelFeature) -> String in LevelGates.lockLine(f) } ?? "Not open yet")
            return
        }
        if case .airStayListing(let id)? = request { stayPayers[id] = nil; push(.stayListing(id), hereWhenLocked: true); return }
        let target: NavRoute = tab.map { (t: PhoneTab) -> NavRoute in NavRoute.appTab(t) } ?? NavRoute.app(app)
        if pushIsRepeat(target) { return }
        if app == .settings { FeedbackScreenMemory.shared.remember() }
        appRequest = request
        if !above, tab == nil, request == nil, self.tab == .phone, phonePath.isEmpty, let kept = appPages[app] {
            lastPush = LastPush(route: target, at: Date())
            setStack(.phone, kept)
        } else {
            push(target, hereWhenLocked: forCompany, above: above)
        }
    }

    func appOpen(_ app: PhoneApp) -> Bool { engine.map { (e: GameEngine) -> Bool in app.isOpen(e) } ?? true }

    func open(_ link: PhoneLink) { openApp(link.app, tab: link.tab) }

    func openStore() {
        if tab != .custom, let reason = tabLockReason(.custom) { MBHaptics.play(.refuse); tellTabLocked(.custom, reason: reason); return }
        showRoot(of: .custom)
    }

    func showOnMap(offerID: String) {
        if tab != .build, let reason = tabLockReason(.build) { MBHaptics.play(.refuse); tellTabLocked(.build, reason: reason); return }
        mapFocus = offerID
        showRoot(of: .build)
    }

    private func showRoot(of t: AppTab) {
        if tab != t {
            if !path(for: t).isEmpty { popToRoot(t) }
            switchTab(t)
        } else if !path(for: t).isEmpty {
            clearStack(t)
            rootTokens[t] = rootToken(t) + 1
        }
    }

    func openStoreGold() {
        push(.goldPacks)
    }

    func openVentures() {
        openMarket(tab: .exchange)
    }

    func openBank(tab: BankTab = .account, applyLoan: Double? = nil) {
        openApp(.bank, request: .bank(BankRequest(tab: tab, applyLoan: applyLoan)))
    }

    var pendingLoanApply: Double?
    var mapFocus: String?
    var mapShown = true

    func openMarket(companyID: Int? = nil) {
        openApp(.market, request: .market(companyID: companyID ?? 0))
    }

    func openReviews(companyID: Int) {
        openApp(.reviews, request: .reviews(companyID: companyID))
    }

    func openMarket(tab: MarketUI.Tab) {
        openApp(.market, request: .marketTab(tab))
    }

    func openMessage(_ id: Int) {
        if let m = engine?.state.messages.first(where: { (x: Message) -> Bool in x.id == id }), m.hasAnswerPage {
            openAnswerPage(id)
        } else {
            openApp(.inbox, request: .message(id))
        }
    }

    func openFriends() {
        if path(for: tab).last == .app(.profile) { appRequest = .friends; return }
        openApp(.profile, request: .friends)
    }

    func openFriendRace() {
        guard appOpen(.rankings) else { openFriends(); return }
        openApp(.rankings, tab: .board, request: .friendRace)
    }

    func takeFriendRaceRequest() -> Bool {
        guard case .friendRace? = appRequest else { return false }
        appRequest = nil
        return true
    }


    func takeReviewsRequest() -> Int? {
        guard case .reviews(let companyID)? = appRequest else { return nil }
        appRequest = nil
        return companyID
    }

    func takeFriendsRequest() -> Bool {
        guard case .friends? = appRequest else { return false }
        appRequest = nil
        return true
    }

    func follow(_ route: PushRoute) {
        switch route {
        case .message(let id): openMessage(id)
        case .inbox: openApp(.inbox, tab: .inbox)
        case .buy: openApp(.marketplace, tab: .buy, request: .marketMode(.browse))
        case .myListings: openApp(.marketplace, tab: .buy, request: .marketMode(.mine))
        case .offers: openApp(.inbox, tab: .inbox, request: .privateOffers)
        case .tax: openBank(tab: .tax)
        case .trouble: push(.moneyTrouble)
        case .insurance: openApp(.atlas)
        case .map: selectTab(.build, resetRoot: true)
        case .goals: openGoals(tab: .missions)
        case .groupGoals: openGroupGoals()
        case .pass: openGoals(tab: .pass)
        case .homes: openHouse()
        case .auctions: openApp(.marketplace, tab: .auctions)
        case .shares: openVentures()
        case .friends: openFriends()
        case .race: openFriendRace()
        case .rankings: openApp(.rankings, tab: .board)
        case .home: selectTab(.company, resetRoot: true)
        case .suppliers, .franchise:
            guard let id = engine?.state.companies.first?.id else { selectTab(.company, resetRoot: true); return }
            if route == .suppliers { openCompany(id, section: .suppliers) } else { openGroupEntity(companyID: id) }
        }
    }

    func openGroupGoals() {
        selectTab(.group, resetRoot: true)
        appRequest = .groupGoals
    }

    func takeGroupGoalsRequest() -> Bool {
        guard case .groupGoals? = appRequest else { return false }
        appRequest = nil
        return true
    }

    func takeMarketModeRequest() -> MarketMode? {
        guard case .marketMode(let mode)? = appRequest else { return nil }
        appRequest = nil
        return mode
    }
    func takePrivateOffersRequest() -> Bool {
        guard case .privateOffers? = appRequest else { return false }
        appRequest = nil
        return true
    }
    func takeAuctionListing() -> String? {
        guard case .auctionListing(let id)? = appRequest else { return nil }
        appRequest = nil
        return id
    }
    func takeGoalsRequest() -> (tab: GoalsTab, focus: String?)? {
        guard case .goals(let t, let focus)? = appRequest else { return nil }
        appRequest = nil
        return (t, focus)
    }
    func takeNewsPlayersRequest() -> Bool {
        guard case .newsPlayers? = appRequest else { return false }
        appRequest = nil
        return true
    }
    func takeNewsWeatherRequest() -> Bool {
        guard case .newsWeather? = appRequest else { return false }
        appRequest = nil
        return true
    }
    func takeMessageRequest() -> Int? {
        guard case .message(let id)? = appRequest else { return nil }
        appRequest = nil
        return engine?.state.messages.contains(where: { $0.id == id }) == true ? id : nil
    }
    func takeBankRequest() -> BankRequest? {
        guard case .bank(let r)? = appRequest else { return nil }
        appRequest = nil
        return r
    }
    func takeMarketRequest() -> Int? {
        guard case .market(let id)? = appRequest else { return nil }
        appRequest = nil
        return id
    }
    func takeMarketEquipmentRequest() -> (companyID: Int, equipmentID: String)? {
        guard case .marketEquipment(let companyID, let equipmentID)? = appRequest else { return nil }
        appRequest = nil
        return (companyID, equipmentID)
    }
    func takeMarketTabRequest() -> MarketUI.Tab? {
        guard case .marketTab(let t)? = appRequest else { return nil }
        appRequest = nil
        return t
    }
    func openHome(buildingID: Int) {
        guard engine?.home(buildingID: buildingID) != nil else { return }
        openHouse(HomeKey.building(buildingID))
    }

    func openRentedHome(_ key: String) {
        guard engine?.homeTenancyKeys().contains(key) == true else { return }
        openHouse(key)
    }

    func houseRoute(_ key: String? = nil) -> NavRoute {
        let owned: [Home] = engine?.homes() ?? []
        if let key, owned.contains(where: { $0.id == key }) { return .house(key) }
        return .house(owned.count == 1 ? owned[0].id : "")
    }

    func openHouse(_ key: String? = nil) { push(houseRoute(key), hereWhenLocked: true) }

    func openMarketHomes() { openApp(.marketplace, tab: .buy, request: .marketHomes) }

    func openMarketLook(_ look: String) { openApp(.marketplace, tab: .buy, request: .marketLook(look)) }

    func takeMarketLookRequest() -> String? {
        guard case .marketLook(let look)? = appRequest else { return nil }
        appRequest = nil
        return look
    }

    func takeMarketHomesRequest() -> Bool {
        guard case .marketHomes? = appRequest else { return false }
        appRequest = nil
        return true
    }

    func buildHome(_ classID: HomeClassID, plot: BuildingKind) {
        act { (e: inout GameEngine) in e.expectBuiltHome(classID) }
        push(.findLand(plot))
    }

    func openStayListing(_ offerID: String, companyID: Int) {
        openApp(.airStay, request: .airStayListing(offerID))
        stayPayers[offerID] = companyID
    }

    func stayPayer(_ offerID: String) -> Int { stayPayers[offerID] ?? 0 }

    func takeAirStayRequest() -> Int? {
        guard case .airStay(let id)? = appRequest else { return nil }
        appRequest = nil
        return id
    }
    func takeAirStayLettingRequest() -> Int? {
        guard case .airStayLetting(let id)? = appRequest else { return nil }
        appRequest = nil
        return id
    }
    func takeStatsRequest() -> Bool {
        guard case .stats? = appRequest else { return false }
        appRequest = nil
        return true
    }
    func takeAtlasRequest() -> Int? {
        guard case .atlas(let id)? = appRequest else { return nil }
        appRequest = nil
        return id
    }
    func forgetPageHistory() {
        var quiet = Transaction()
        quiet.disablesAnimations = true
        withTransaction(quiet) {
            for t in AppTab.allCases {
                if !path(for: t).isEmpty { stackBoxes[t]?.routes = [] }
                if t != .company { rootTokens[t] = rootToken(t) + 1 }
                topTaps[t] = topTap(t) + 1
            }
            dayMemory = [:]
            appPages = [:]
            appRequest = nil
        }
    }

    private func resetNavigation() {
        keptSummaries = [:]
        keptStamps = [:]
        preparing = [:]
        preparingGame &+= 1
        dayMemory = [:]
        appPages = [:]
        tab = .company
        for box in stackBoxes.values where !box.routes.isEmpty { box.routes = [] }
        rootTokens = [:]; appRequest = nil
        dayTaps = DayTapGuard()
        dailySheet = nil; dayReport = nil; lastDayReport = nil; workerPopup = nil; seedUpdateMarks(); dayChip = nil; decisionQueue = []; events.resetAll()
    }

    func go(_ action: Suggestion.Action) {
        MBHaptics.play(.tick)
        switch action {
        case .openMessage(let id): openMessage(id)
        case .openCompany(let id, let key): openCompany(id, section: key.flatMap { CompanySection(key: $0) })
        case .openLoans:
            let short: Double = max(0, -(engine?.state.cash ?? 0))
            openBank(tab: .loans, applyLoan: short > 0 ? (short / 100).rounded(.up) * 100 : nil)
        case .openInvest: openMarket(tab: .invest)
        case .openTax: openBank(tab: .tax)
        case .newCompany: push(.newCompany)
        case .openGoal(let link): if !openLadderLink(link) { openGoals(tab: .missions) }
        }
    }

    var unreadCount: Int { memo("unread") { $0.inboxBadgeCount } ?? 0 }
    var openDecisionCount: Int { memo("openDecisions") { $0.pendingDecisionCount } ?? 0 }
}

extension Int {
    var weeksText: String { "\(self) \(self == 1 ? "week" : "weeks")" }
    var peopleText: String { "\(self) \(self == 1 ? "person" : "people")" }
    func noun(_ singular: String, plural: String? = nil) -> String { self == 1 ? singular : (plural ?? singular + "s") }
    func countText(_ singular: String, plural: String? = nil) -> String { "\(self) " + noun(singular, plural: plural) }
}

@MainActor
enum ProfileStore {
    private static let key = "ledger.profile.progress"
    private static var cache: ProfileProgress = stored()

    private static func stored() -> ProfileProgress {
        guard let d = UserDefaults.standard.data(forKey: key), let p = try? JSONDecoder().decode(ProfileProgress.self, from: d) else { return ProfileProgress() }
        return p
    }

    static var current: ProfileProgress { cache }

    static func record(_ p: ProfileProgress) {
        let merged: ProfileProgress = cache.merged(with: p)
        guard merged != cache else { return }
        cache = merged
        if let d = try? JSONEncoder().encode(merged) { UserDefaults.standard.set(d, forKey: key) }
    }

    static func adopt(into e: inout GameEngine) {
        let known: ProfileProgress = cache
        e.update { s, _, _ in _ = PlayerLevel.adopt(&s, profile: known) }
        record(PlayerLevel.profile(of: e.state))
    }
}
