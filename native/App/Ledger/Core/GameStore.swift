import SwiftUI
import Observation
import GameCore
import Countries
import Finance
import Businesses
import Investments
import Events
import SaveSystem
import Simulation
import UIKit

enum AppTab: String, Hashable, CaseIterable, Identifiable {
    case custom, group, company, projects, phone
    var id: String { rawValue }
    var title: String { switch self { case .company: return "Home"; case .custom: return "Store"; case .group: return "Group"; case .projects: return "Startups"; case .phone: return "Phone" } }
    var symbol: String {
        switch self { case .company: return "house"; case .custom: return "bag"; case .group: return "square.stack.3d.up"; case .projects: return "lightbulb"; case .phone: return "iphone" }
    }
    var mbIcon: MBIcon {
        switch self { case .custom: return .store; case .group: return .group; case .company: return .home; case .projects: return .rocket; case .phone: return .phone }
    }
    var glyph: String {
        switch self { case .company: return Glyph.home; case .custom: return Glyph.shopBag; case .group: return Glyph.group; case .projects: return Glyph.ventures; case .phone: return Glyph.phone }
    }
    var accent: Color {
        switch self { case .company: return Theme.gold; case .custom: return Color(hex: 0xE0BC5E); case .group: return Color(hex: 0x7F9BC4); case .projects: return Color(hex: 0xE0BC5E); case .phone: return Color(hex: 0x86B890) }
    }
    static let launch: AppTab = .company
    static func from(raw: String) -> AppTab { AppTab(rawValue: raw) ?? .launch }
}

struct ReturnInfo: Equatable {
    var from: AppTab
    var dest: AppTab
    var destDepth: Int
}

enum AppRequest: Equatable {
    case message(Int)
    case bank(BankRequest)
    case market(companyID: Int)
    case marketTab(MarketUI.Tab)
    case airStay(companyID: Int)
    case techPro(companyID: Int, equipmentID: String)
    case atlas(companyID: Int)
    case ventures
    case newsPlayers
    case auctionListing(String)
    /// Goals on one tab, optionally scrolled to and pulsing one row.
    case goals(tab: GoalsTab, focus: String?)
    /// World on one of its government pages.
    case world(WorldSection)
    case reports(ReportKind)
}

struct OutcomeNote: Identifiable, Equatable {
    let id = UUID()
    var chosen: String
    var result: String
    /// The one screen an answered decision is about, shown as a link under the result.
    var link: DecisionLink? = nil
}

struct OutcomeCapture {
    var lines: [String] = []
    var refused = false
    var told = false
}

struct DayChanges: Equatable {
    var netWorth: Double = 0
    var cash: Double = 0
    var revenue: Double = 0
    var debt: Double = 0
}

struct PaymentNotice: Equatable, Identifiable {
    let id = UUID()
    var amount: Double
    var from: String
}

struct HomeEvent: Equatable, Identifiable {
    let id = UUID()
    var glyph: String
    var text: String
    var day: String
}

@MainActor
@Observable
final class GameStore {
    let events = MBEventCenter()
    @ObservationIgnored var postedWeather: Set<String> = []
    @ObservationIgnored var errorIsSave = false

    var equippedScreenBackground: String? { SeasonModel.shared.pass.equipped[SeasonReward.Kind.screenBackground.rawValue] }

    var engine: GameEngine? {
        didSet {
            memoBox.removeAll(keepingCapacity: true)
            revision &+= 1
            if let e = engine, !isShowcase {
                ProfileStore.record(PlayerLevel.profile(of: e.state))
                SeasonModel.shared.activate(save: Self.saveID(e.state))
            }
        }
    }
    @ObservationIgnored private var memoBox: [String: Any] = [:]
    nonisolated static func saveID(_ s: GameState) -> String { "seed" + String(s.seed) }
    func memo<T>(_ key: String, _ compute: (GameEngine) -> T) -> T? {
        guard let e = engine else { return nil }
        // Look the key up first: a missing key cast straight to an optional T reads as a stored nil and nothing is ever computed.
        if let held = memoBox[key], let v = held as? T { return v }
        let v: T = compute(e)
        memoBox[key] = v
        return v
    }
    var netWorthNow: NetWorth? { memo("nw") { $0.netWorth } }
    var dayHistoryNow: DayHistory? { memo("hist") { $0.dayHistory } }
    func netWorthSeriesNow(days: Int) -> [Double] { memo("nws\(days)") { $0.netWorthSeries(days: days) } ?? [] }
    var suggestionsNow: [Suggestion] { memo("sugg8") { $0.suggestions(limit: 8) } ?? [] }
    var teamOverviewNow: TeamOverview? { memo("team") { $0.teamOverview() } }
    private(set) var outcomes: [OutcomeNote] = []
    @ObservationIgnored var outcomeCapture: OutcomeCapture?
    var errorText: String?

    // Set by the day turn in GameStore+DayTurn.swift.
    var isAdvancing = false
    var isDayTurning = false
    var morning: MorningSummary?
    var recap: RecapSummary?
    var awayReport: WelcomeBackSummary?
    private(set) var revision: Int = 0
    let dayTurn = MBDayTurn()
    @ObservationIgnored var ambient: MBAmbient?
    @ObservationIgnored var motion: MBMotionContext?
    @ObservationIgnored var turnPayload: DayTurnPayload?
    @ObservationIgnored var turnTask: Task<Void, Never>?
    @ObservationIgnored var premiumOpen: Bool = false
    private(set) var reportSheet: ReportDigest?
    var homeCliffhanger: Int = 0
    /// Opens Goals on a tab and row. When Goals is already the top screen only the request changes, so it never stacks twice.
    func openGoals(tab: GoalsTab? = nil, focus: String? = nil) {
        let request: AppRequest? = tab.map { (t: GoalsTab) -> AppRequest in AppRequest.goals(tab: t, focus: focus) }
        if path(for: self.tab).last == .app(.season) { appRequest = request; return }
        openApp(.season, request: request)
    }

    /// Opens the Battle Pass levels, which scroll to the reward waiting to be claimed.
    func openSeasonPass() { push(.seasonPass) }

    /// Opens Goals on the tab that holds a waiting reward, so a claim lands on the right list.
    func openClaimableGoals() {
        guard let t = GoalsFeed.claimTarget(missions: missionsReady, claims: openGoalClaims) else { openGoals(); return }
        openGoals(tab: t.tab, focus: t.focus)
    }
    var playStreakShown: Int {
        guard let e = engine else { return 0 }
        let n: Int = PlayStreak.current(e.state, today: GameStore.calendarDay())
        return n >= PlayStreak.showFrom ? n : 0
    }
    static func calendarDay() -> Int { TrustedClock.today() }
    func scheduleReminders() {
        guard let e = engine else { return }
        Reminders.schedule(SessionHooks.reminders(e.state))
    }
    static let leftAtKey = "ledger.leftAt"
    func noteLeaving() {
        whenIdle { [weak self] in
            guard let self, var e = self.engine else { return }
            e.markSeen()
            self.engine = e
            UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: GameStore.leftAtKey)
        }
    }
    private(set) var dayChip: DayChip?
    private(set) var lastDayChanges = DayChanges()
    private(set) var paymentNotice: PaymentNotice?
    var seenMarks: UpdateMarks = UpdateMarks.load("seen") { didSet { memoBox["badges"] = nil } }
    @ObservationIgnored var pendingSeen: [String] = []
    @ObservationIgnored var seenFlushScheduled = false
    @ObservationIgnored var visitBaselines: [String: UpdateMarks] = [:]
    var visitFresh: [String: Set<String>] = [:]
    // Which control a route was opened from, so the grow starts from that control.
    var zoomSlots: [String: String] = [:]
    var workerPopup: WorkerPopupRef?
    /// The reward shown in the shared preview and claim popup.
    var rewardReveal: RewardReveal?
    /// Rewards that arrived while another was open; shown one after another.
    @ObservationIgnored var rewardQueue: [RewardReveal] = []
    private(set) var homeEvents: [HomeEvent] = []
    private func logEvents(_ items: [HomeEvent]) {
        guard !items.isEmpty else { return }
        homeEvents = Array((items + homeEvents).prefix(12))
    }
    private(set) var dailySheet: DailyDigest?

    var gameOverShown = false
    var gameOverPreview = false
    var tab: AppTab = AppTab.launch { didSet { if tab != oldValue { routeChanged() } } }
    private(set) var previousTab: AppTab?
    func returnToPreviousTab() {
        guard let p = previousTab, p != tab else { return }
        selectTab(p, resetRoot: false)
    }
    private struct LastPush { var route: NavRoute; var tab: AppTab; var at: Date }
    @ObservationIgnored private var lastPush: LastPush?
    private(set) var stacks: [AppTab: [NavRoute]] = [:] { didSet { routeChanged() } }
    private(set) var rootTokens: [AppTab: Int] = [:]
    private(set) var appRequest: AppRequest?
    private(set) var loadProblem: String?
    /// True from launch until the saved game has been read, so the first frame never waits for the file.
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
    /// `-showcase-level N` raises the showcase game to player level N, so features that open late can be shown.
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

    /// The showcase game takes minutes to simulate in a debug build, so it is kept on disk per build and set of flags and read back on the next launch.
    private static func makeShowcase() -> GameEngine? {
        if !has("-showcase-fresh"), let cache = showcaseCache, cache.hasSave(slot: showcaseKey), let state = try? cache.load(slot: showcaseKey),
           let (data, events, marketing) = try? GameEngine.loadResources() {
            var e = GameEngine(state: state, data: data, events: events, marketing: marketing)
            if e.state.rest["dayHist"] == nil { e.recordDay() }
            if let level = showcaseLevel { e.setShowcaseLevel(level) }
            return e
        }
        guard var e = try? GameEngine.showcase(wealthy: has("-showcase-rich"), board: has("-showcase-board"), extraTrades: showcaseTrades) else { return nil }
        if has("-showcase-empire") {
            e.setShowcaseLevel(max(showcaseLevel ?? 25, 20))
            let missing: [String] = e.addShowcaseEmpire()
            if !missing.isEmpty { print("showcase empire missing: " + missing.joined(separator: ", ")) }
        }
        if let cache = showcaseCache { try? cache.save(e.state, slot: showcaseKey, summary: cache.summary(of: e.state, trades: e.data.catalog)) }
        if let level = showcaseLevel { e.setShowcaseLevel(level) }
        return e
    }

    init() {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Ledger/Saves", isDirectory: true)
        let store: SaveStore? = try? SaveStore(directory: base)
        saves = store
        writer = store.map { SaveWriter(store: $0) }
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-seedSave"), !isShowcase, let saves, let e = try? GameEngine.showcase(wealthy: true) {
            try? saves.save(e.state, summary: saves.summary(of: e.state, trades: e.data.catalog))
        }
        #endif
        if isShowcase, let e = Self.makeShowcase() { engine = e }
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
            return AuctionPurse(cash: e.auctionBalance, priceLevel: e.auctionPriceLevel, format: { (n: Int) -> String in cur.display(Double(n) * cur.rate).tidyMoney })
        }
        StoreSession.shared.cashText = { [weak self] (amount: Int) -> String in self?.engine?.boxCashText(amount) ?? String(amount) }
        StoreSession.shared.cashHandler = { [weak self] (amount: Int, id: String, label: String) -> Void in self?.whenIdle { self?.settleAuctionCash(amount, claimID: id, label: label) } }
        StoreSession.shared.holdHandler = { [weak self] (units: Int) -> Void in self?.whenIdle { self?.holdAuctionBids(units) } }
        StoreSession.shared.adminHandler = { [weak self] (on: Bool) -> Void in self?.whenIdle { self?.applyAdminLevels(on) } }
        StoreSession.shared.grantHandler = { [weak self] (reward: ServerGiftReward) -> Void in self?.showRewards("Sent to you", reward.unlockables) }
        StoreSession.shared.lootHandler = { [weak self] (id: String) -> Void in
            // The find is shown with its picture and can be put on at once.
            if let found = Unlockable(itemID: id) { self?.showRewards("Mission find", [found]) }
            else { self?.tell("Mission find", "You found a new look with your mission reward. Wear it in Customise.", tone: "good") }
        }
    }

    /// Keeps the cash of the bids the player leads out of the spendable balance; a no-op when the amount is already held.
    func holdAuctionBids(_ units: Int) {
        guard let e = engine, e.auctionHeld != max(0, units) else { return }
        act({ $0.syncAuctionHold(units) })
    }

    func settleAuctionCash(_ amount: Int, claimID: String, label: String) {
        act({ $0.settleAuctionCash(amount, claimID: claimID, label: label) })
    }

    func claimBoxMoney(_ amount: Int, claimID: String) {
        guard let paid = act({ $0.claimBoxMoney(amount, claimID: claimID) }) ?? nil, paid > 0 else { return }
        if let cur = engine?.homeCurrency { tell("Prize paid", "+" + cur.display(paid) + " from your box.", tone: "good") }
    }

    var hasGame: Bool { engine != nil }
    var isShowcaseGame: Bool { isShowcase }

    // Test hooks: used by the launch arguments, test URLs and the hidden gallery.
    /// Clears every queued reward, popup and notice so a test run opens on a clear Home. Nothing is saved.
    func calmDown() {
        if var e = engine {
            _ = e.takeCelebrations()
            _ = e.takeJournal()
            if let r = e.pendingReportPrompt() { e.dismissReportPrompt(r) }
            engine = e
        }
        events.resetAll()
        rewardReveal = nil; rewardQueue = []; reportSheet = nil; dailySheet = nil; outcomes = []; dayChip = nil
    }

    func debugCelebrate(_ c: Celebration) { postCelebrations([c]) }

    func debugAlert() -> Bool {
        guard let m = engine?.state.inbox.last(where: { $0.isAlert }) else { return false }
        postSource(.message(m))
        return true
    }
    var hasSavedGame: Bool { saves?.hasSave() ?? false }

    func money(_ v: Double) -> String { (engine?.homeCurrency.display(v) ?? String(Int(saturating: v))).tidyMoney }
    func short(_ v: Double) -> String { (engine?.homeCurrency.short(v) ?? String(Int(saturating: v))).tidyMoney }
    func money(_ v: Double, in co: Company) -> String { (engine?.currency(for: co).display(v) ?? String(Int(saturating: v))).tidyMoney }
    func short(_ v: Double, in co: Company) -> String { (engine?.currency(for: co).short(v) ?? String(Int(saturating: v))).tidyMoney }

    func loadCurrent() async {
        guard let saves else { return }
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

    /// Reads the saved game off the main thread, after the first frame is on screen.
    func loadInitialSave() async {
        guard isLoadingSave, let saves else { isLoadingSave = false; return }
        let result: Result<GameEngine, Error> = await Task.detached(priority: .userInitiated) { () -> Result<GameEngine, Error> in
            Result {
                let state: GameState = try saves.load()
                let (data, events, marketing) = try GameEngine.loadResources()
                var e = GameEngine(state: state, data: data, events: events, marketing: marketing)
                if e.state.rest["dayHist"] == nil { e.recordDay() }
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
        syncPlayerCompanies()
        refreshPending(); syncAdminLevels(); syncMissions()
        showReturnRecap()
    }

    func showReturnRecap() {
        prepareWelcomeBack()
    }

    private func noteLoadFailure(_ error: Error, saves: SaveStore) {
        let kept: Bool = saves.keepUnreadable()
        loadProblem = Self.describe(error) + (kept ? " A copy of your save was kept on this device." : "")
    }

    func currentSaveSummary() -> SaveSummary? {
        saves?.slots().first { $0.slot == "current" }?.summary
    }

    nonisolated static func describe(_ error: Error) -> String {
        switch error {
        case SaveError.notAGameSave: return "The file is not a Ledger save."
        case SaveError.newerThanThisApp(let v): return "It was saved by a newer version of Ledger (save format \(v)). Update the app to open it."
        case SaveError.unreadable(let why): return "The file is damaged: \(why)."
        case is DecodingError: return "The file is damaged and its contents could not be read."
        default: return error.localizedDescription
        }
    }

    private nonisolated static func buildEngine(_ state: GameState) throws -> GameEngine {
        let (data, events, marketing) = try GameEngine.loadResources()
        var e = GameEngine(state: state, data: data, events: events, marketing: marketing)
        if e.state.rest["dayHist"] == nil { e.recordDay() }
        return e
    }

    private func start(with state: GameState) throws {
        var e = try Self.buildEngine(state)
        if !isShowcase { ProfileStore.adopt(into: &e) }
        engine = e
    }

    /// Queues a save; the file is written in the background a moment later.
    func save(backup: Bool = false) {
        guard !isShowcase, let saves, let engine, let writer else { return }
        writer.schedule(engine.state, summary: saves.summary(of: engine.state, trades: engine.data.catalog), backup: backup)
        talks.save(to: saves.directory)
    }

    /// Writes the save now. Used before leaving the app or touching save files.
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

    func slotList() -> [(slot: String, summary: SaveSummary?)] { saves?.slots() ?? [] }

    /// Slots are separate careers: the current one is parked under its own name and the chosen one continues from its latest state.
    func switchCareer(to slot: String) async {
        guard !isShowcase, let saves, slot != "current", saves.hasSave(slot: slot) else { return }
        isLoadingSave = true
        defer { isLoadingSave = false }
        save()
        await writer?.flush()
        let name: String = careerName
        let r: SwitchResult = await Task.detached(priority: .userInitiated) { () -> SwitchResult in
            do {
                if saves.hasSave() { guard try saves.park(as: name) != nil else { return .refused("Your career could not be put aside.") } }
                guard try saves.unpark(slot) else { return .refused("That career could not be opened.") }
                return .engine(try GameStore.buildEngine(saves.load()))
            } catch { return .refused("That career could not be opened. " + GameStore.describe(error)) }
        }.value
        switch r {
        case .engine(var e):
            if !isShowcase { ProfileStore.adopt(into: &e) }
            engine = e; loadProblem = nil; resetNavigation(); restoreEvents(); save()
            refreshPending()
        case .refused(let text):
            errorIsSave = false; errorText = text
        }
    }

    @discardableResult
    func parkForNewCareer() async -> Bool {
        guard !isShowcase, let saves, engine != nil else { return false }
        isLoadingSave = true
        defer { isLoadingSave = false }
        save()
        await writer?.flush()
        let name: String = careerName
        let r: Result<Bool, Error> = await Task.detached(priority: .userInitiated) { Result { try saves.park(as: name) != nil } }.value
        switch r {
        case .success(let parked):
            guard parked else { return false }
            resetNavigation(); engine = nil
            return true
        case .failure(let error):
            errorIsSave = false; errorText = "Your career could not be put aside. " + Self.describe(error)
            return false
        }
    }

    private var careerName: String {
        guard let s = engine?.state else { return "Career" }
        return SaveStore.cleanSlotName(s.companies.first?.name ?? s.player.name) ?? "Career"
    }

    func deleteSlot(_ slot: String) { try? saves?.delete(slot: slot) }

    @discardableResult
    func renameSlot(_ slot: String, to raw: String) -> Bool { (try? saves?.renameSlot(slot, to: raw)) ?? false }

    @discardableResult
    func newGame(name: String, countryCode: String, story: LifeStory = .loan, cityID: String? = nil, ambition: String? = nil, tradeID: String? = nil, companyName: String? = nil, channel: SalesChannel? = nil) async -> Bool {
        RememberedDetails.clearAll()
        let r: Result<GameEngine, Error> = await Task.detached(priority: .userInitiated) {
            Result { try GameEngine.newGame(countryCode: countryCode, playerName: name, cityID: cityID, story: story, ambition: ambition, tradeID: tradeID, companyName: companyName, chooseFirstItem: true, channel: channel) }
        }.value
        switch r {
        case .success(var e):
            ProfileStore.adopt(into: &e)
            if let old = engine, !isShowcase { SeasonModel.shared.succeed(save: Self.saveID(old.state), with: Self.saveID(e.state)) }
            engine = e
            loadProblem = nil
            resetNavigation()
            restoreEvents()
            save()
            refreshPending()
            return true
        case .failure(let error):
            errorIsSave = false; errorText = "Could not start a game: \(error)"
            return false
        }
    }

    func restoreBackup(text: String) async -> String? {
        guard let saves else { return "Saving is not available." }
        isLoadingSave = true
        defer { isLoadingSave = false }
        if engine != nil { save() }
        await writer?.flush()
        let current: GameState? = engine?.state
        let r: SwitchResult = await Task.detached(priority: .userInitiated) { () -> SwitchResult in
            do {
                let state: GameState = try saves.importLegacy(text: text)
                let id: String = GameStore.saveID(state)
                for row in saves.slots() where row.slot != "current" {
                    if let parked = try? saves.load(slot: row.slot), GameStore.saveID(parked) == id { return .refused("This career is in the slot \(row.slot). Open it there.") }
                }
                var here: GameState? = current
                if here == nil, saves.hasSave() { here = try? saves.load() }
                if let here {
                    if GameStore.saveID(here) == id {
                        guard (state.week, state.day) > (here.week, here.day) else { return .refused("This phone already has this career at the same point or later.") }
                    } else {
                        let name: String = SaveStore.cleanSlotName(here.companies.first?.name ?? here.player.name) ?? "Career"
                        guard try saves.park(as: name) != nil else { return .refused("Your career could not be put aside.") }
                    }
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

    func backupText() -> String? {
        guard let engine, let d = try? JSONEncoder().encode(engine.state) else { return nil }
        return String(data: d, encoding: .utf8)
    }

    func quitToMenu() async {
        save()
        await writer?.flush()
        resetNavigation(); events.resetAll(); gameOverShown = false; gameOverPreview = false; engine = nil
    }

    // Set by the day turn in GameStore+DayTurn.swift.
    @ObservationIgnored var idleWork: [() -> Void] = []
    @ObservationIgnored private var dayTask: UIBackgroundTaskIdentifier = .invalid

    /// Runs `work` now, or right after the day being computed has been applied, so no write lands on an engine about to be replaced.
    func whenIdle(_ work: @escaping () -> Void) {
        if isAdvancing { idleWork.append(work) } else { work() }
    }

    func nextDay() {
        guard !isAdvancing, blockingMessageID == nil, !isDayTurning, morning == nil, recap == nil, !events.alarmPending, events.stage == nil, let start = engine else { return }
        isAdvancing = true
        beginDayTurn()
        seedUpdateMarks()
        let span = Perf.begin(.dayAdvance)
        let today: Int = GameStore.calendarDay()
        let mark: DayProfitMark? = profitMark
        dayTask = UIApplication.shared.beginBackgroundTask(withName: "ledger.day") { [weak self] in self?.endDayTask() }
        Task { @MainActor [weak self] in
            let result: DayResult = await Task.detached(priority: .userInitiated) { DayCompute.run(start, today: today, mark: mark) }.value
            guard let self else { return }
            let seasonReady: Int = self.seasonRewardsReady()
            let payload: DayTurnPayload = await Task.detached(priority: .userInitiated) { DayTurnPayload.make(result, seasonReady: seasonReady) }.value
            self.arrive(payload)
            DispatchQueue.main.async { Perf.end(.dayAdvance, span) }
            self.endDayTask()
        }
    }

    private func endDayTask() {
        guard dayTask != .invalid else { return }
        UIApplication.shared.endBackgroundTask(dayTask)
        dayTask = .invalid
    }

    var blockingMessageID: Int? {
        let id: Int = memo("blocking") { $0.blockingMessage?.id ?? Int.min } ?? Int.min
        return id == Int.min ? nil : id
    }

    @ObservationIgnored private var profitMark: DayProfitMark?

    func applyDay(_ r: DayResult) {
        let span = Perf.begin(.dayApply)
        defer { Perf.end(.dayApply, span) }
        engine = r.engine
        SeasonModel.shared.observe(r.engine.state)
        StoreSession.shared.receiveLevel(r.engine.playerLevel.level)
        drainJournal(.day, netWorthBefore: r.nwBefore ?? 0)
        postUnlocks()
        if UIApplication.shared.applicationState == .background { saveForBackground() } else if r.outcome.completedWeek { save(backup: r.engine.state.week % 4 == 0) } else { save() }
        postCelebrations(r.celebrations)
        postWeatherWarnings()
        refreshCashStage(posting: true)
        let weekClosed: Bool = r.outcome.completedWeek
        Task { @MainActor in
            await JointVentureCoordinator.shared.sync(self)
            AssociationStore.shared.syncMembers(self)
            // Online suppliers report the week's deliveries as it closes, wherever the player is in the app.
            if weekClosed, SupplyMarketStore.shared.service is SupabaseSupplyMarketService { SupplyMarketStore.shared.sync(self) }
            // Startup milestones, refunds and releases follow the weeks, not the screen.
            if weekClosed { StartupMarketStore.shared.sync(self) }
        }
        profitMark = r.mark
        lastDayChanges = DayChanges(netWorth: r.daily.netWorthChange ?? 0, cash: r.daily.cashChange ?? 0, revenue: r.daily.revenue, debt: r.debtAfter - r.debtBefore)
        var todaysPayment: PaymentNotice?
        if let p = r.payment {
            let notice = PaymentNotice(amount: p.amount, from: p.from)
            todaysPayment = notice
            paymentNotice = notice
        }
        var logged: [HomeEvent] = []
        if let n = todaysPayment { logged.append(HomeEvent(glyph: Glyph.ovCoin, text: "Payments of \(short(n.amount)) from \(n.from)", day: r.daily.dateLabel)) }
        if lastDayChanges.debt < -0.5 { logged.append(HomeEvent(glyph: Glyph.bank, text: "Loans repaid by \(short(-lastDayChanges.debt))", day: r.daily.dateLabel)) }
        for line in r.daily.wentWell.prefix(2) { logged.append(HomeEvent(glyph: Glyph.check, text: line.tidyMoney, day: r.daily.dateLabel)) }
        for c in r.celebrations.prefix(2) { logged.append(HomeEvent(glyph: Glyph.achievements, text: c.title, day: r.daily.dateLabel)) }
        logEvents(logged)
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
        if recap == nil, !isDayTurning, let d = e.pendingReportDigest() {
            recap = RecapSummary.make(e, digest: d)
            events.setCovered(true)
        }
    }

    func finishRecap(ads: AdCoordinator) {
        guard let r = recap else { return }
        if !r.isReplay {
            let week: Int = engine?.state.week ?? 0
            let m4: Bool = engine.map { (e: GameEngine) -> Bool in PlayerGoals.ladder(e.state)?.first(where: { (g: PlayerGoals.LadderGoal) -> Bool in g.id == "M4" })?.done ?? true } ?? true
            act { e -> Bool in
                if let p = e.pendingReportPrompt() { e.dismissReportPrompt(p) }
                return true
            }
            if r.kind == .week {
                notificationsWaiting = true
                ratingWaiting = r.headline > 0
                let blocking: Bool = blockingMessageID != nil
                Task { await ads.weekReportContinued(reportWeek: week, m4Done: m4, blockingInboxOpen: blocking) }
            }
        }
        recap = nil
        events.setCovered(false)
        requestRatingIfDue()
    }

    func dismissDailySheet() {
        dailySheet = nil
        ratingWaiting = true
        requestRatingIfDue()
    }

    /// True while the rating prompt is waiting for the day summary's popups and notices to clear.
    @ObservationIgnored private var ratingWaiting = false

    /// True when no popup, celebration, unlock or reward is on screen or queued.
    private var calmMoment: Bool { !popupOpen && events.stage == nil && rewardReveal == nil && rewardQueue.isEmpty }

    /// True while the notification permission ask waits for a calm moment.
    @ObservationIgnored private var notificationsWaiting = false

    /// Asks the system for a rating once the day summary is closed and nothing else is on screen, never after a loss and at most once per app version.
    /// The notification permission follows only when no rating is pending or just shown, so two system alerts never meet.
    func requestRatingIfDue() {
        if ratingWaiting, calmMoment, let e = engine {
            ratingWaiting = false
            let key = "ratingAskedVersion"
            let version: String = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"
            if RatingPrompt.isDue(week: e.state.week, day: e.state.day, gameOver: e.state.isGameOver, version: version,
                                  lastAskedVersion: UserDefaults.standard.string(forKey: key)), RatingRequest.ask() {
                UserDefaults.standard.set(version, forKey: key)
                return
            }
        }
        if notificationsWaiting, !ratingWaiting, calmMoment {
            notificationsWaiting = false
            Reminders.askOnce()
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

    func dailyGoal() -> PlayerGoals.DailyGoal? {
        guard var e = engine else { return nil }
        let before: JSONValue? = e.state.rest["dy59"]
        let goal: PlayerGoals.DailyGoal? = e.dailyGoal()
        if e.state.rest["dy59"] != before && !isAdvancing {
            engine = e
            save()
        }
        return goal
    }

    var claimableGoals: [GoalClaims.Claimable] { engine?.claimableGoals(now: Date()) ?? [] }

    func claimGoal(_ kind: GoalClaims.Kind, id: String) {
        guard case .claimed(let title, let reward, let cash)? = act({ $0.claimGoal(kind: kind, id: id) }) else { return }
        MBHaptics.play(.rewardRise)
        // A goal that gives an outfit shows it with its picture, ready to put on.
        let prize: Unlockable = Unlockable.goalReward(reward)
        if case .reward = prize {
            var items: [Unlockable] = [prize]
            if cash > 0, let cur = engine?.homeCurrency { items.append(.cash("+" + cur.display(cash))) }
            showRewards("Reward claimed", items)
            return
        }
        var parts: [String] = [title]
        if !reward.isEmpty { parts.append(reward) }
        if cash > 0, let cur = engine?.homeCurrency { parts.append("+" + cur.display(cash)) }
        tell("Reward claimed", parts.joined(separator: ". "), tone: "good")
    }

    func answer(_ message: Message, option: Int) {
        act { $0.answer(messageID: message.id, option: option) }
    }

    func markRead(_ id: Int) {
        whenIdle { [weak self] in
            guard let self, var e = self.engine, e.state.inbox.contains(where: { $0.id == id && !$0.isRead }) || e.tutorialStep != nil else { return }
            e.markMessageRead(id)
            self.engine = e
            self.noteTutorialDone()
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

    func saved(_ what: String) { show("Saved: \(what)", tone: "n") }

    func show(_ text: String, tone: String = "n") {
        switch tone {
        case "bad", "warn":
            tell("", text, tone: tone)
        default:
            outcomeCapture?.lines.append(text.tidyText)
            if outcomeCapture == nil {
                var e = MBEvent.toast(text.tidyText, tone: MBEvent.Tone(store: tone))
                e.row = .playerNotice
                post(e)
            }
        }
    }

    func tell(_ title: String, _ text: String, tone: String = "n") {
        outcomeCapture?.refused = true
        var e = MBEvent.toast(text.tidyText, title: title, tone: MBEvent.Tone(store: tone))
        e.row = tone == "bad" || tone == "warn" ? .actionRefused : .playerNotice
        post(e)
    }

    func tellLocked(_ app: PhoneApp, reason: String) {
        var text: String = reason
        if let g = app.gate, let item = engine?.unlockRoadmap().first(where: { (i: UnlockRoadmapItem) -> Bool in i.id == "gate." + g.rawValue }), !item.detail.isEmpty {
            text += "\n" + item.detail
        }
        postSource(.locked(title: app.title + " is locked", text: text))
    }

    func tabLockReason(_ t: AppTab) -> String? {
        guard t == .projects, let e = engine else { return nil }
        if !LevelGates.isOpen(.ventures, e.state) { return LevelGates.lockLine(.ventures) }
        guard !Gates.isOpen(.ventures, e.state, data: e.data) else { return nil }
        return Gate.ventures.lockText ?? "Not unlocked yet"
    }

    func tellTabLocked(_ t: AppTab, reason: String) {
        var text: String = reason
        if !reason.hasPrefix("Unlocks at level"), let item = engine?.unlockRoadmap().first(where: { (i: UnlockRoadmapItem) -> Bool in i.id == "gate." + Gate.ventures.rawValue }), !item.detail.isEmpty {
            text += "\n" + item.detail
        }
        postSource(.locked(title: t.title + " is locked", text: text))
    }

    func tellLuxury(name: String, price: String, itemID: String? = nil) {
        postSource(.luxury(name: name, price: price, itemID: itemID))
    }

    func announceAnswer(label: String, effects: [String], ok: Bool, messageTitle: String = "", companyID: Int = 0) {
        guard ok else { tell("Not applied", "That answer could not be applied: the message is no longer open.", tone: "warn"); return }
        outcome(chosen: label, result: effects.joined(separator: "\n"))
    }

    func outcome(chosen: String, result: String, link: DecisionLink? = nil) {
        let c: String = chosen.tidyText
        let r: String = result.tidyText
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
    func dismissOutcome() {
        if !outcomes.isEmpty { outcomes.removeFirst() }
        requestRatingIfDue()
    }

    func go(popup action: Suggestion.Action) {
        if case .openMessage(let id) = action { MBHaptics.play(.tick); openMessage(id) } else { go(action) }
    }

    var returnInfo: ReturnInfo? { nil }
    var returnTab: AppTab? { nil }
    func returnToOrigin() {}

    func path(for tab: AppTab) -> [NavRoute] { stacks[tab] ?? [] }
    var phonePath: [NavRoute] { path(for: .phone) }
    var customPath: [NavRoute] { path(for: .custom) }
    func depth(_ tab: AppTab) -> Int { path(for: tab).count }
    func rootToken(_ tab: AppTab) -> Int { rootTokens[tab] ?? 0 }

    func setPath(_ new: [NavRoute], for tab: AppTab) {
        let old = path(for: tab)
        var next = new
        if new.count == old.count + 1, var last = new.last {
            if last == .market {
                appRequest = .market(companyID: 0)
                last = .app(.market)
            }
            next = Self.collapse(old, pushing: last)
            // A link straight to a Manage page lands on the company with that page above it, so back goes one level at a time.
            if case .companyPart(let id, let section, let part) = last, section == .operations, let ops = OpsPart(rawValue: part), ops != .setup {
                next = Self.collapse(Self.collapse(old, pushing: .companyAt(id, .operations)), pushing: .ops(id, ops.rawValue))
            }
        }
        guard next != old else { return }
        stacks[tab] = next
    }

    static func collapse(_ old: [NavRoute], pushing route: NavRoute) -> [NavRoute] {
        var base = old
        if route.companyID != nil, base.last == .newCompany { base.removeLast() }
        if let i = base.lastIndex(where: { $0.key == route.key }) { return Array(base.prefix(i)) + [route] }
        return base + [route]
    }

    func push(_ route: NavRoute, on target: AppTab? = nil) {
        let t = target ?? tab
        let now: Date = Date()
        if let last = lastPush, last.route == route, last.tab == t, now.timeIntervalSince(last.at) < 0.4 { return }
        lastPush = LastPush(route: route, tab: t, at: now)
        ScreenOpenTimer.begin(route.key)
        setPath(path(for: t) + [route], for: t)
    }

    func replaceTop(with route: NavRoute) {
        let t = tab
        var base = path(for: t)
        guard !base.isEmpty else { push(route, on: t); return }
        base.removeLast()
        if let i = base.lastIndex(where: { $0.key == route.key }) { base = Array(base.prefix(i)) }
        MBHaptics.play(.select)
        stacks[t] = base + [route]
    }

    func openCompany(_ id: Int, section: CompanySection? = nil, part: String? = nil) {
        if section == .market { openMarket(companyID: id); return }
        if section == .chain { openGroupEntity(companyID: id); return }
        let route = NavRoute.make(id, section, part)
        let target = tab
        Task { @MainActor [weak self] in self?.push(route, on: target) }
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

    private func clearStack(_ tab: AppTab) { stacks[tab] = [] }

    func selectTab(_ t: AppTab, resetRoot: Bool = false) {
        if let reason = tabLockReason(t) { MBHaptics.play(.refuse); tellTabLocked(t, reason: reason); return }
        if t == tab {
            popToRoot(t)
        } else {
            if resetRoot { popToRoot(t) }
            previousTab = tab
            TabSwitchTimer.begin(t)
            tab = t
        }
        if appRequest != nil { appRequest = nil }
    }

    func popToRoot(_ t: AppTab) {
        let deep: Bool = !(stacks[t] ?? []).isEmpty
        clearStack(t)
        if deep || t != tab { rootTokens[t] = rootToken(t) + 1 }
        if appRequest != nil { appRequest = nil }
    }

    func openApp(_ app: PhoneApp, request: AppRequest? = nil) {
        appRequest = request
        if app == .store { selectTab(.custom); noteVisit(app.rawValue); return }
        push(.app(app))
        Task { @MainActor [weak self] in try? await Task.sleep(for: .milliseconds(450)); self?.noteVisit(app.rawValue) }
    }

    func openVentures() {
        if let reason = tabLockReason(.projects) { MBHaptics.play(.refuse); tellTabLocked(.projects, reason: reason); return }
        if tab != .projects { selectTab(.projects, resetRoot: false) }
        clearStack(.projects)
        appRequest = .ventures
    }

    func noteVisit(_ key: String) {
        whenIdle { [weak self] in
            if let self, var e = self.engine, e.noteVisit(app: key) { self.engine = e }
        }
    }

    func openBank(_ account: BankAccountID, tab: BankTab = .loans, applyLoan: Double? = nil) {
        openApp(.bank, request: .bank(BankRequest(account: account, tab: tab, applyLoan: applyLoan)))
    }

    var pendingLoanApply: Double?

    func openMarket(companyID: Int? = nil) {
        openApp(.market, request: .market(companyID: companyID ?? 0))
    }

    func openMarket(tab: MarketUI.Tab) {
        openApp(.market, request: .marketTab(tab))
    }

    func openMessage(_ id: Int) { openApp(.inbox, request: .message(id)) }

    func takeVenturesRequest() -> Bool {
        guard case .ventures? = appRequest else { return false }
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
    func takeMessageRequest() -> Int? {
        guard case .message(let id)? = appRequest else { return nil }
        appRequest = nil
        return engine?.state.inbox.contains(where: { $0.id == id }) == true ? id : nil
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
    func takeMarketTabRequest() -> MarketUI.Tab? {
        guard case .marketTab(let t)? = appRequest else { return nil }
        appRequest = nil
        return t
    }
    func takeAirStayRequest() -> Int? {
        guard case .airStay(let id)? = appRequest else { return nil }
        appRequest = nil
        return id
    }
    func takeTechProRequest() -> (companyID: Int, equipmentID: String)? {
        guard case .techPro(let id, let item)? = appRequest else { return nil }
        appRequest = nil
        return (id, item)
    }
    func takeAtlasRequest() -> Int? {
        guard case .atlas(let id)? = appRequest else { return nil }
        appRequest = nil
        return id
    }
    private func resetNavigation() {
        tab = .company
        stacks = [:]; rootTokens = [:]; appRequest = nil
        reportSheet = nil; dailySheet = nil; workerPopup = nil; seedUpdateMarks(); outcomes = []; dayChip = nil; events.resetAll()
    }

    func go(_ action: Suggestion.Action) {
        MBHaptics.play(.tick)
        switch action {
        case .openMessage(let id): openMessage(id)
        case .openCompany(let id, let key): openCompany(id, section: key.flatMap { CompanySection(key: $0) })
        case .openLoans:
            let short: Double = max(0, -(engine?.state.cash ?? 0))
            openBank(.personal, tab: .loans, applyLoan: short > 0 ? (short / 100).rounded(.up) * 100 : nil)
        case .openInvest: openMarket(tab: .invest)
        case .openTax: openBank(.personal, tab: .statements)
        case .newCompany: push(.newCompany)
        }
    }

    var unreadCount: Int { memo("unread") { $0.state.inbox.filter { !$0.isRead || $0.status == "open" }.count } ?? 0 }
    var openDecisionCount: Int { memo("openDecisions") { $0.ownerDecisions.count } ?? 0 }
}

extension Int {
    var weeksText: String { "\(self) \(self == 1 ? "week" : "weeks")" }
    var peopleText: String { "\(self) \(self == 1 ? "person" : "people")" }
    func countText(_ singular: String, plural: String? = nil) -> String { "\(self) \(self == 1 ? singular : (plural ?? singular + "s"))" }
}

extension Currency {
    func tidyShort(_ v: Double) -> String { short(v).tidyMoney }
    func tidyDisplay(_ v: Double) -> String { display(v).tidyMoney }
}

extension String {
    var tidyMoney: String { TidyMoney.tidy(self) }
}

enum TidyMoney {
    private static let rules: [(regex: NSRegularExpression, template: String)] = {
        var list: [(String, String)] = [
            ("(?<=\\d)[\u{00A0}\u{202F}\u{2009}](?=\\d)", ","),
            ("(?<=[£$€¥]\\d{1,3}) (?=\\d{3}(?!\\d))", ","),
            ("(?<=[£$€¥]\\d{1,3},\\d{3}) (?=\\d{3}(?!\\d))", ","),
        ]
        for unit in ["k", "M", "bn"] { list.append(("(?<=\\d) \(unit)\\b", unit)) }
        list.append(("(?<=\\d|\\dk|\\dM|\\dbn) (?=(kr|zł|(?!CEO|CFO|COO|CTO|VAT|PAYE)[A-Z]{3})(?![A-Za-z]))", "\u{00A0}"))
        return list.compactMap { (p: (String, String)) -> (regex: NSRegularExpression, template: String)? in
            guard let r = try? NSRegularExpression(pattern: p.0) else { return nil }
            return (r, p.1)
        }
    }()
    private static let lock = NSLock()
    private static var cache: [String: String] = [:]
    private static let digits = CharacterSet.decimalDigits

    static func tidy(_ s: String) -> String {
        guard mayChange(s) else { return s }
        lock.lock()
        let hit: String? = cache[s]
        lock.unlock()
        if let hit { return hit }
        var t: String = s
        for rule in rules {
            let range = NSRange(t.startIndex..<t.endIndex, in: t)
            t = rule.regex.stringByReplacingMatches(in: t, options: [], range: range, withTemplate: rule.template)
        }
        lock.lock()
        if cache.count > 4000 { cache.removeAll(keepingCapacity: true) }
        cache[s] = t
        lock.unlock()
        return t
    }

    static func mayChange(_ s: String) -> Bool {
        var p1: Unicode.Scalar = " ", p2: Unicode.Scalar = " ", p3: Unicode.Scalar = " "
        for c in s.unicodeScalars {
            if c == " " || c == "\u{00A0}" || c == "\u{202F}" || c == "\u{2009}" {
                if digits.contains(p1) { return true }
                if (p1 == "k" || p1 == "M") && digits.contains(p2) { return true }
                if p1 == "n" && p2 == "b" && digits.contains(p3) { return true }
            }
            p3 = p2; p2 = p1; p1 = c
        }
        return false
    }
}

@MainActor
enum ProfileStore {
    private static let key = "ledger.profile.progress"
    private static var cache: ProfileProgress = stored()

    private static func stored() -> ProfileProgress {
        guard let d = UserDefaults.standard.data(forKey: key), let p = try? JSONDecoder().decode(ProfileProgress.self, from: d) else { return ProfileProgress() }
        return p
    }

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
