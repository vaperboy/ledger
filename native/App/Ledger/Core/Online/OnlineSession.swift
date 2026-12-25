import Foundation
import Observation
import UIKit
import GameCore
import Events
import Simulation
import Businesses
import Finance
import Countries
import OnlineLogic

enum OnlineBackend {
    private static var standInOnly: Bool {
        ProcessInfo.processInfo.arguments.contains("-showcase") || NSClassFromString("XCTestCase") != nil
    }

    static func make() -> any OnlineService {
        if let mode = TestHooks.shared.net {
            let sim = NetSimTransport(FakeSupabase(), mode, forSeconds: TestHooks.shared.netFor)
            return SupabaseOnlineService(baseURL: URL(string: "https://sim.ledger.invalid")!, apiKey: "sim", tokens: SimTokens(), transport: ResilientTransport(base: sim))
        }
        guard OnlineConfig.useServer, !standInOnly, let url = OnlineConfig.projectURL else { return standIn }
        let tokens = SupabaseIdentityProvider(baseURL: url, apiKey: OnlineConfig.publishableKey)
        return SupabaseOnlineService(baseURL: url, apiKey: OnlineConfig.publishableKey, tokens: tokens, transport: ResilientTransport())
    }

    static let standIn: MockOnlineService = MockOnlineService()

    static let shared: any OnlineService = make()

    static func analyticsSender(_ service: any OnlineService) -> Analytics.Sender {
        { (events: [AnalyticsEvent]) in try await service.trackEvents(events) }
    }
}

enum InviteLink {
    static let scheme = "ledger"
    static let codeHost = "friend"
    static let tokenHost = "invite"
    static let page = "https://ledger.vitoma.no/invite.html"

    static func normalised(_ raw: String) -> String? {
        let chars: [Character] = raw.uppercased().filter { $0.isLetter || $0.isNumber }
        guard chars.count == 7 else { return nil }
        return String(chars[0..<3]) + "-" + String(chars[3..<7])
    }

    static func token(_ raw: String) -> String? {
        let low: String = raw.lowercased()
        return low.count == 20 && low.allSatisfy { $0.isASCII && $0.isHexDigit } ? low : nil
    }

    static func pageURL(token raw: String) -> URL? {
        guard let t = token(raw), var comps = URLComponents(string: page) else { return nil }
        comps.queryItems = [URLQueryItem(name: "t", value: t)]
        return comps.url
    }

    static func message(link: URL) -> String { "Add me as a friend in Magnate: \(link.absoluteString)" }

    static func code(from url: URL) -> String? {
        if url.scheme == scheme, url.host == codeHost { return normalised(url.lastPathComponent) }
        return query("c", of: url).flatMap(normalised)
    }

    static func token(from url: URL) -> String? {
        if url.scheme == scheme, url.host == tokenHost { return token(url.lastPathComponent) }
        return query("t", of: url).flatMap(token)
    }

    static func value(from url: URL) -> String? { code(from: url) ?? token(from: url) }

    private static func query(_ name: String, of url: URL) -> String? {
        let web: Bool = url.scheme == "https" && (url.path.hasSuffix("/functions/v1/invite") || url.absoluteString.hasPrefix(page + "?"))
        guard web else { return nil }
        return URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first(where: { $0.name == name })?.value
    }
}

enum LeaseIssue: String, Identifiable {
    case otherDevice, saveConflict
    var id: String { rawValue }
}

@MainActor enum DeviceIdentity {
    private static let key = "ledger.online.deviceID"

    static var current: String {
        if let id = UIDevice.current.identifierForVendor?.uuidString { return id }
        if let saved = UserDefaults.standard.string(forKey: key) { return saved }
        let made: String = UUID().uuidString
        UserDefaults.standard.set(made, forKey: key)
        return made
    }
}

enum AccountGameArrival: Equatable, Sendable { case opened, nothingSaved, failed }

enum AccountChoice: Equatable {
    case confirmSignIn(SignInProvider)
    case chooseGame(AccountSwitchOffer)

    func twoGames(playsHere: Bool) -> AccountSwitchOffer? {
        guard playsHere, case .chooseGame(let offer) = self, offer.savedGame != nil else { return nil }
        return offer
    }
}

@MainActor @Observable
final class OnlineSession {
    enum State: Equatable { case guest, signedIn(SignInProvider?) }

    private(set) var state: State = .guest
    var offline: Bool { OnlineLink.shared.quality == .offline }
    private(set) var isLinking = false
    private(set) var pausedByPlayer = false { didSet { quietLink() } }
    private(set) var identityChecked = false
    private(set) var accountKnown = false
    private(set) var profile: PlayerProfile?
    private(set) var status: AccountStatus?
    private(set) var access: OnlineAccess?
    private(set) var termsVersion = 0
    private(set) var isAdmin = false
    private(set) var isBetaTester = false
    private(set) var accountID: String?
    private(set) var linkReward: LinkRewardResult?
    private(set) var pulse: WorldPulse?
    private(set) var friendActivity: FriendActivity = .empty
    private(set) var pendingInvite: String?
    private(set) var signInOptions: [SignInProvider] = []
    var accountChoice: AccountChoice?
    var leaseIssue: LeaseIssue?
    private(set) var leasePaused = false
    var problem: String?
    var notice: String?

    @ObservationIgnored let service: any OnlineService
    @ObservationIgnored private var deviceRegistered = false
    @ObservationIgnored private var sharedWeek: Int?
    @ObservationIgnored private var reconnectTask: Task<Void, Never>?
    @ObservationIgnored private var lastGameUpload: Date?
    private var lastSaveRev: Int? {
        get { UserDefaults.standard.object(forKey: Self.saveRevKey + (accountID ?? "")) as? Int }
        set { UserDefaults.standard.set(newValue, forKey: Self.saveRevKey + (accountID ?? "")) }
    }
    private static let saveRevKey = "ledger.online.saveRev."
    private static let boards: any LeaderboardService = LeaderboardBackend.make()
    private static let adminKey = "ledger.online.adminAccounts"
    private static let inviteKey = "ledger.online.pendingInvite"

    init(service: any OnlineService = OnlineBackend.shared) {
        self.service = service
        pendingInvite = UserDefaults.standard.string(forKey: Self.inviteKey)
    }

    var isSignedIn: Bool { if case .signedIn = state { return true }; return false }
    var provider: SignInProvider? { if case .signedIn(let p) = state { return p }; return nil }
    var isLinked: Bool { provider != nil }
    private var appleRequiredHere: Bool { service.createsAccountsItself || TestHooks.shared.requireApple }
    var appleLinked: Bool { !appleRequiredHere || (access?.appleLinked ?? (provider == .apple)) }
    var needsApple: Bool { isSignedIn && !appleLinked }
    func termsWereAccepted() { termsVersion += 1 }
    var termsSettled: Bool { termsVersion >= 0 && Terms.accepted }
    var isGuest: Bool { appleRequiredHere && identityChecked && !isSignedIn && (!accountKnown || pausedByPlayer) }
    var noConnection: Bool { appleRequiredHere && !isGuest && termsSettled && OnlineLink.shared.offlineConfirmed }
    var mustSignInWithApple: Bool { appleRequiredHere && identityChecked && !isGuest && !(isSignedIn && appleLinked) }
    var canLink: Bool { !isLinking && !isLinked && (isSignedIn || !service.createsAccountsItself || (isGuest && !pausedByPlayer)) }
    var awaitingAdultConfirmation: Bool { isSignedIn && status?.adultConfirmed == false }
    var linkRewardGold: Int { status?.linkRewardGold ?? 0 }

    func start() async {
        if ProcessInfo.processInfo.arguments.contains("-ui-signed-in"), let mock = service as? MockOnlineService { _ = try? await mock.signIn(with: .apple) }
        OnlineLink.shared.probeAllowed = service.createsAccountsItself
        AccountGate.shared.isGuest = { [weak self] () -> Bool in self?.isGuest ?? false }
        AccountGate.shared.cityIsShared = { [weak self] () -> Bool in
            guard let self else { return false }
            return self.service.createsAccountsItself && !self.isGuest
        }
        guard service.createsAccountsItself else {
            await connect()
            accountKnown = isSignedIn
            identityChecked = true
            if TestHooks.shared.linkOffline { OnlineLink.pinOffline() }
            return
        }
        await findAccount()
        scheduleReconnect(after: 0)
    }

    private func findAccount() async {
        accountKnown = await service.holdsAccount()
        identityChecked = true
        quietLink()
    }

    private func quietLink() { OnlineLink.shared.quiet = pausedByPlayer || isGuest }

    private func connect() async {
        guard !isSignedIn, !pausedByPlayer, Terms.accepted || !service.createsAccountsItself else { return }
        do {
            let account = try await service.startSession(createIfMissing: false)
            OnlineLink.shared.observe(.reply(seconds: 0))
            adopt(account)
            await finishSignIn()
        } catch OnlineError.offline {
            OnlineLink.shared.observe(.failure(connect: true))
        } catch OnlineError.notSignedIn {
            accountKnown = false
            quietLink()
        } catch {}
    }

    private func finishSignIn() async {
        await refreshStatus()
        if status?.adultConfirmed == true {
            profile = try? await service.myProfile()
            await collectLinkReward()
        } else if status?.adultConfirmed == false, !(await confirmAdult()) {
            problem = nil
        }
    }

    private func scheduleReconnect(after delay: UInt64 = 3) {
        guard reconnectTask == nil, service.createsAccountsItself, accountKnown, !isSignedIn else { return }
        reconnectTask = Task { [weak self] in
            var wait: UInt64 = delay
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: wait * 1_000_000_000)
                guard let self, self.accountKnown, !self.isSignedIn, !self.pausedByPlayer else { break }
                await self.connect()
                if self.isSignedIn || !self.accountKnown { break }
                wait = self.offline ? min(max(wait, 3) * 2, 120) : 3
            }
            self?.reconnectTask = nil
        }
    }

    private func adopt(_ account: OnlineAccount) {
        accountID = account.playerID
        state = .signedIn(account.provider)
        accountKnown = true
        identityChecked = true
        pausedByPlayer = false
        isAdmin = Self.rememberedAdmins().contains(account.playerID)
    }

    func resume() {
        pausedByPlayer = false
        Task {
            if !accountKnown { await findAccount() }
            scheduleReconnect(after: 0)
        }
    }

    func refreshStatus() async {
        guard isSignedIn else { return }
        let s: AccountStatus
        do { s = try await service.accountStatus() } catch { return }
        status = s
        setAdmin(s.isAdmin)
        if StoreSession.shared.isAdmin != s.isAdmin { await StoreSession.shared.load() }
        isBetaTester = s.isBetaTester ?? false
        await refreshAccess()
        await WorldRulesSync.refresh()
    }

    func refreshAccess() async {
        guard isSignedIn, appleRequiredHere else { return }
        access = try? await service.onlineAccess()
        guard let current = access, current.appleLinked, current.attestRequired, !current.attested else { return }
        await service.verifyDevice()
        access = try? await service.onlineAccess()
    }

    private static func rememberedAdmins() -> Set<String> { Set(UserDefaults.standard.stringArray(forKey: adminKey) ?? []) }

    private func setAdmin(_ on: Bool) {
        isAdmin = on
        guard let id = accountID else { return }
        var all: Set<String> = Self.rememberedAdmins()
        if on { all.insert(id) } else { all.remove(id) }
        UserDefaults.standard.set(Array(all), forKey: Self.adminKey)
    }

    func loadSignInOptions() async {
        let options: [SignInProvider] = await service.signInOptions()
        if !options.isEmpty || signInOptions.isEmpty { signInOptions = options }
    }

    @discardableResult
    func connect(_ request: SignInRequest, engine: GameEngine? = nil, store: GameStore? = nil) async -> Bool {
        problem = nil
        notice = nil
        isLinking = true
        defer { isLinking = false }
        do {
            guard await service.holdsSession() else { return try await enter(request, engine: engine ?? store?.engine, store: store) }
            let account: OnlineAccount
            do { account = try await service.link(request) } catch OnlineError.notSignedIn {
                return try await enter(request, engine: engine ?? store?.engine, store: store)
            }
            adopt(account)
            await finishSignIn()
            await uploadGame(from: engine, force: true)
            return true
        } catch OnlineError.cancelled {
            return false
        } catch OnlineError.identityTaken(let provider) {
            if case .apple = request { await offerSwitch(request) } else { accountChoice = .confirmSignIn(provider) }
            return false
        } catch {
            problem = (error as? LocalizedError)?.errorDescription ?? "Could not sign in. Try again."
            return false
        }
    }

    private func enter(_ request: SignInRequest, engine: GameEngine?, store: GameStore?) async throws -> Bool {
        let offer: AccountSwitchOffer = try await service.prepareSwitch(request)
        let playsHere: Bool = engine != nil || store?.hasSavedGame == true
        if offer.savedGame != nil, playsHere {
            accountChoice = .chooseGame(offer)
            return false
        }
        if offer.savedGame != nil, let store {
            await finishSwitch(offer, loadGame: true, store: store)
            return isSignedIn
        }
        adopt(try await service.completeSwitch())
        await finishSignIn()
        if offer.name == nil { await bringName() }
        await PushAlerts.sync(service: service, signedIn: true)
        await StoreSession.shared.load()
        if offer.savedGame == nil { await uploadGame(from: engine, force: true) }
        return true
    }

    private func bringName() async {
        let name: String = ProfileLocal.shared.name
        guard !name.isEmpty, ProfileRules.problem(with: name) == nil else { return }
        ProfileLocal.shared.nameTaken = await claimUsername(name) == .taken
    }

    func offerSwitch(_ request: SignInRequest) async {
        accountChoice = nil
        problem = nil
        isLinking = true
        defer { isLinking = false }
        do {
            accountChoice = .chooseGame(try await service.prepareSwitch(request))
        } catch OnlineError.cancelled {
        } catch {
            problem = (error as? LocalizedError)?.errorDescription ?? "Could not sign in. Try again."
        }
    }

    func finishSwitch(_ offer: AccountSwitchOffer, loadGame: Bool, store: GameStore) async {
        accountChoice = nil
        problem = nil
        isLinking = true
        defer { isLinking = false }
        let account: OnlineAccount
        do { account = try await service.completeSwitch() } catch {
            problem = (error as? LocalizedError)?.errorDescription ?? "Could not switch accounts. Try again."
            return
        }
        clearAccount()
        let loaded: Bool = loadGame && offer.savedGame != nil ? await loadAccountGame(into: store) : false
        let trouble: String? = problem
        adopt(account)
        await finishSignIn()
        if let trouble { problem = trouble }
        if loadGame, offer.savedGame != nil {
            if loaded { lastSaveRev = try? await service.saveRevision(slot: 0) }
        } else if offer.savedGame != nil {
            await replaceAccountGame(store: store)
        } else {
            if offer.name == nil { await bringName() }
            await uploadGame(from: store.engine, force: true)
            notice = "Signed in to your account."
        }
        await PushAlerts.sync(service: service, signedIn: true)
        await StoreSession.shared.load()
    }

    func openAccountGame(into store: GameStore) async -> AccountGameArrival {
        problem = nil
        isLinking = true
        defer { isLinking = false }
        do {
            guard try await service.accountGame() != nil else { return .nothingSaved }
        } catch {
            problem = "Your saved game could not be reached. Try again."
            return .failed
        }
        guard await loadAccountGame(into: store) else {
            problem = problem ?? notice ?? "Your saved game could not be opened. Try again."
            return .failed
        }
        lastSaveRev = try? await service.saveRevision(slot: 0)
        return .opened
    }

    private func loadAccountGame(into store: GameStore) async -> Bool {
        guard let text = try? await service.accountGame(), let json = AccountGameCodec.unpack(text) else {
            problem = "Signed in, but the account's game could not be loaded."
            return false
        }
        guard store.keepThisGameAside() else {
            problem = "Signed in, but this phone's game could not be copied first, so nothing was replaced."
            return false
        }
        if let refusal = await store.restoreBackup(text: json) {
            notice = refusal
            return false
        }
        notice = "Signed in. The account's game is on this device now."
        return true
    }

    private func replaceAccountGame(store: GameStore) async {
        if store.engine == nil {
            guard store.hasSavedGame else { return }
            await store.loadCurrent()
        }
        guard store.engine != nil else {
            problem = "Signed in, but this phone's game could not be opened, so the account's game was not replaced."
            return
        }
        guard let text = try? await service.accountGame(), store.keepAside(accountGame: AccountGameCodec.unpack(text) ?? text) else {
            problem = "Signed in, but the account's game could not be copied first, so it was not replaced."
            return
        }
        _ = try? await service.claimDevice(DeviceIdentity.current, takeover: true)
        await resetCloudSave(from: store.engine)
        guard lastSaveRev != nil else {
            problem = "Signed in, but the server has not taken this phone's game yet. Both games are safe on this phone."
            return
        }
        notice = "Signed in. This phone's game is on the account now, and the older one is kept on this phone."
    }

    func cancelAccountChoice() {
        accountChoice = nil
        Task { await service.cancelSwitch() }
    }

    func resetCloudSave(from engine: GameEngine?) async {
        guard isLinked, status?.adultConfirmed == true else { return }
        try? await service.resetSaveSlot(slot: 0, device: DeviceIdentity.current)
        lastSaveRev = nil
        await uploadGame(from: engine, force: true)
    }

    func uploadGame(from engine: GameEngine?, force: Bool = false) async {
        guard isLinked, status?.adultConfirmed == true, let e = engine else { return }
        if !force, let last = lastGameUpload, Date().timeIntervalSince(last) < 180 { return }
        guard let data = try? JSONEncoder().encode(e.state) else { return }
        let info = AccountGameInfo(updatedAt: Date(), week: e.state.week, title: e.state.companies.first?.name ?? e.state.player.name, day: e.state.day,
                                   netWorth: e.state.netWorthHistory.last, countryCode: e.state.homeCountryCode, company: e.state.liveCompanies.first?.name, player: e.state.player.name,
                                   shops: KeptGame.shops(e.state.liveCompanies), shopCount: e.state.liveCompanies.count)
        guard let text = AccountGameCodec.pack(stateJSON: data, info: info) else { return }
        guard !leasePaused else { return }
        do {
            let receipt: SaveReceipt = try await service.saveGame(slot: 0, payload: text, expect: lastSaveRev, force: force, device: DeviceIdentity.current)
            lastSaveRev = receipt.rev
            lastGameUpload = Date()
        } catch OnlineError.rejected(let why) {
            if Self.refused(why, key: "other_device") { pauseForLease() }
            if Self.refused(why, key: "save_conflict") { leaseIssue = .saveConflict }
        } catch {}
    }

    private static func refused(_ why: String, key: String) -> Bool {
        why == key || why == ConflictVoice.voice(serverKey: key, amount: "", context: .none).text
    }

    private func pauseForLease() {
        leasePaused = true
        leaseIssue = .otherDevice
    }

    private func followLease() {
        if OnlineActions.shared.leaseHeldElsewhere {
            if !leasePaused { pauseForLease() }
        } else {
            leasePaused = false
            if leaseIssue == .otherDevice { leaseIssue = nil }
        }
    }

    func claimDevice(takeover: Bool) async {
        await OnlineActions.shared.claim(takeover: takeover)
        followLease()
    }

    func keepThisGame(from engine: GameEngine?) async {
        leaseIssue = nil
        await uploadGame(from: engine, force: true)
    }

    func loadNewerGame(into store: GameStore) async {
        leaseIssue = nil
        guard let text = try? await service.accountGame(), let json = AccountGameCodec.unpack(text) else {
            problem = "The newer game could not be loaded."
            return
        }
        notice = await store.restoreBackup(text: json) ?? "The newer game is on this device now."
        lastSaveRev = try? await service.saveRevision(slot: 0)
    }

    @discardableResult
    func confirmAdult() async -> Bool {
        problem = nil
        do {
            profile = try await service.createProfile(adultConfirmed: true)
            await refreshStatus()
            await collectLinkReward()
            return true
        } catch {
            problem = (error as? LocalizedError)?.errorDescription ?? "Could not create the profile. Try again."
            return false
        }
    }

    private func collectLinkReward() async {
        guard isLinked, let s = status, !s.linkRewardClaimed else { return }
        guard let r = try? await service.claimLinkReward() else { return }
        if r.granted { linkReward = r }
        await refreshStatus()
        await StoreSession.shared.load()
    }

    func dismissLinkReward() { linkReward = nil }

    func signOut() async {
        await service.signOut()
        pausedByPlayer = service.createsAccountsItself
        clearAccount()
    }

    private func clearAccount() {
        state = .guest
        profile = nil
        status = nil
        access = nil
        isAdmin = false
        isBetaTester = false
        accountID = nil
        ServerWorldStore.shared.reset()
        PlayerMarketModel.shared.clear()
        linkReward = nil
        pulse = nil
        friendActivity = .empty
        deviceRegistered = false
        sharedWeek = nil
        lastGameUpload = nil
        leasePaused = false
        leaseIssue = nil
        OnlineActions.shared.signOut()
        AccountSyncCoordinator.shared.signOut()
    }

    func deleteAccount() async {
        problem = nil
        do {
            try await service.deleteAccount()
            Analytics.shared.clear()
            accountKnown = false
            pausedByPlayer = false
            clearAccount()
        } catch {
            problem = (error as? LocalizedError)?.errorDescription ?? "Could not delete the account. Try again."
        }
    }

    func deletionPreview() async -> DeletionPreview? {
        problem = nil
        do { return try await service.deletionPreview() } catch {
            problem = (error as? LocalizedError)?.errorDescription ?? "Could not check the account. Try again."
            return nil
        }
    }

    func exportData() async -> URL? {
        problem = nil
        do {
            let data = try await service.exportMyData()
            let url: URL = FileManager.default.temporaryDirectory.appendingPathComponent("ledger-my-data.json")
            try data.write(to: url, options: .atomic)
            return url
        } catch {
            problem = (error as? LocalizedError)?.errorDescription ?? "Could not export your data."
            return nil
        }
    }

    func refreshProfile() async {
        guard isSignedIn, status?.adultConfirmed != false else { return }
        if let p = try? await service.myProfile() { profile = p }
    }

    func update(_ change: ProfileUpdate) async -> String? {
        do {
            profile = try await service.updateMyProfile(change)
            return nil
        } catch {
            return (error as? LocalizedError)?.errorDescription ?? "Could not save. Try again."
        }
    }

    func usernameAvailable(_ name: String) async -> UsernameResult? {
        guard isSignedIn else { return nil }
        return try? await service.usernameAvailable(name)
    }

    func claimUsername(_ name: String) async -> UsernameResult? {
        guard isSignedIn else { return nil }
        let result: UsernameResult? = try? await service.claimUsername(name)
        if result == .ok { await refreshProfile() }
        return result
    }

    func shareProgress(from engine: GameEngine?, trigger: AccountSyncTrigger = .backgrounded) async {
        guard isSignedIn, status?.adultConfirmed == true, let e = engine else { return }
        if let id = accountID { AccountSyncCoordinator.shared.bind(accountID: id) }
        await AccountSyncCoordinator.shared.run(trigger, engine: e, service: service)
        if profile == nil { await refreshProfile() }
        let week: Int = e.state.week
        let behind: Bool = week < (profile?.gameWeek ?? 0)
        var change = ProfileUpdate(badges: Self.badges(e))
        if !behind {
            change.companies = Self.companies(e)
            change.level = e.playerLevel.level
            change.gameWeek = week
        }
        _ = await update(change)
        if !behind, let server = service as? SupabaseOnlineService { try? await server.shareCompanyLooks(Self.companyLooks(e)) }
        if !behind, let server = service as? SupabaseOnlineService { try? await server.publishAgencies(e.agencyListings()) }
        await uploadGame(from: e)
        guard let id = accountID else { return }
        await Self.boards.publish(e.leaderboardSubmission(playerID: id))
    }

    private static func badges(_ e: GameEngine) -> [String] {
        let names: [String] = TrophyList.unlocked(e).map { (t: Trophies.Entry) -> String in String(t.name.prefix(40)) }.filter { (n: String) -> Bool in !n.isEmpty }
        return Array(((e.inHallOfFame ? [HallOfFameBadge.name] : []) + names).prefix(64))
    }

    static func companyLooks(_ e: GameEngine) -> [CompanyLookShare] {
        e.state.companies.filter { $0.status == .open }.prefix(12).map { (co: Company) -> CompanyLookShare in
            let style: (theme: String, badge: String) = e.companyStyle(companyID: co.id)
            let sign: (style: SignStyle, lettering: SignLettering) = e.companySign(companyID: co.id)
            return CompanyLookShare(id: "own.\(co.id)", logo: e.companyLogoID(companyID: co.id), hue: style.theme, mark: style.badge, trade: co.type,
                                    sign: sign.style.rawValue, lettering: sign.lettering.rawValue)
        }
    }

    private static func companies(_ e: GameEngine) -> [OnlineCompany] {
        var prices: [Int: Double] = [:]
        for m in e.marketPositions() { if let x = m.priceIndex { prices[m.companyID] = x } }
        return e.state.companies.filter { $0.status == .open }.prefix(12).map { (co: Company) -> OnlineCompany in
            let health: BusinessHealth = e.companyHealth(co).health
            let gap: Double = (prices[co.id] ?? 1) - 1
            let level: Int = gap < -0.08 ? -1 : (gap > 0.08 ? 1 : 0)
            return OnlineCompany(id: "own.\(co.id)", name: co.name, trade: e.tradeName(co), city: e.cityName(co), countryCode: co.countryCode, health: health,
                                 priceLevel: level, staff: min(99_999, e.state.staff(of: co).count))
        }
    }

    func runPresence(store: GameStore) async {
        let live = OnlineLive.shared
        guard isSignedIn, live.environment.foreground else { return }
        var topics: Set<LiveTopic> = [.world]
        if let id = accountID { topics.insert(.user(id)) }
        let ticket = live.subscribe(topics, screen: .other, owner: "presence") { [weak self] event in
            guard let self, Self.worldKinds.contains(event.kind) || event.topic == .world else { return }
            Task { await self.syncWorld(store: store) }
        }
        defer { live.unsubscribe(ticket) }
        while !Task.isCancelled {
            await syncWorld(store: store)
            let seconds: UInt64 = MBMotionContext.shared.lowPower ? 120 : 60
            try? await Task.sleep(nanoseconds: seconds * 1_000_000_000)
        }
    }

    private static let worldKinds: Set<String> = ["settlement", "friends", "gift", "deal", "venture", "supply", "vote"]

    private func reportListedValues(_ e: GameEngine) async {
        let service = OnlineBackend.exchangeLive
        guard service.isLive, let board = try? await service.board() else { return }
        var values: [String: Double] = [:]
        for co in e.state.companies where co.status == .open {
            let cur: Currency = e.currency(for: co)
            values["own.\(co.id)"] = Valuation.companyValue(co, state: e.state, trades: e.data.catalog) / max(cur.rate, 0.000001)
        }
        for l in board where l.mine {
            guard let v = values[l.companyKey], v > 0 else { continue }
            let current: Double = l.navPerShare * Double(l.totalShares)
            let target: Double = min(current * 1.1, max(current * 0.9, v))
            if current > 0, abs(target / current - 1) >= 0.01 { try? await service.reportValue(listingID: l.id, value: target.rounded()) }
        }
    }

    func syncWorld(store: GameStore) async {
        guard isSignedIn else { return }
        if status?.adultConfirmed != true { await finishSignIn() }
        guard status?.adultConfirmed == true else { return }
        if let id = accountID {
            OnlineActions.shared.bind(accountID: id) { (e: MBEvent) in store.events.post(e) }
            AccountSyncCoordinator.shared.bind(accountID: id)
        }
        if !deviceRegistered { deviceRegistered = (try? await service.registerDevice(DeviceIdentity.current)) != nil }
        do {
            pulse = try await service.heartbeat()
            ActivePlayerCache.apply(pulse?.activeByCountry)
        } catch OnlineError.offline {
            ActivePlayerCache.restore()
            return
        } catch OnlineError.notSignedIn {
            clearAccount()
            scheduleReconnect()
            return
        } catch {}
        await OnlineActions.shared.claim()
        followLease()
        await OnlineActions.shared.settleRequestHolds(store)
        await bookSettlements(store: store)
        await store.syncCityWork(service)
        if let server = service as? SupabaseOnlineService { await SharedRentSync.run(store: store, service: server) }
        PlayerMarketGateway.shared.attach(self)
        PlayerMarketModel.shared.warm(self)
        await PlayerMarketGateway.shared.refresh(store: store)
        if !store.isAdvancing, PlayerDealsStore.shared.service is SupabasePlayerDealsService { PlayerDealsStore.shared.sync(store) }
        if !store.isAdvancing, ServerWorldStore.shared.isLive(self) { await ServerWorldStore.shared.refresh(store: store) }
        await syncSharedCompanies(store: store)
        if let e = store.engine, sharedWeek != e.state.week {
            sharedWeek = e.state.week
            await shareProgress(from: e, trigger: .weekPlayed)
            await reportListedValues(e)
        }
        await AccountSyncCoordinator.shared.flush(service: service)
        if !store.isAdvancing { await store.followSharedRebuilds() }
        if let a = try? await service.friendActivity() { friendActivity = a }
        await syncFriendPlay(store: store)
        await PrivateOffersModel.shared.refresh(self, store: store)
        await CityServicesModel.shared.refresh(self, store: store)
        await store.refreshCityNews(online: self)
    }

    private func syncSharedCompanies(store: GameStore) async {
        JointVentureCoordinator.shared.attach(service)
        await JointVentureCoordinator.shared.sync(store)
        let shares: PartnerSharesModel = PartnerSharesModel.shared
        await shares.refresh(self)
        for o in shares.unseenOffers() {
            store.tell("\(o.chairName ?? "A player") invites you into \(o.companyName)",
                       "You are offered \(PartnerShareText.percent(o.pct)) for \(PartnerShareText.money(o.price, o.currency)). Open Market, under Invest, to answer.", tone: "good")
        }
    }

    func syncMarketMoney(store: GameStore) async {
        guard isSignedIn else { return }
        await OnlineActions.shared.settleRequestHolds(store)
        await bookSettlements(store: store)
    }

    func syncValue(from engine: GameEngine?) async {
        guard isSignedIn, status?.adultConfirmed == true, let e = engine else { return }
        if let id = accountID { AccountSyncCoordinator.shared.bind(accountID: id) }
        await AccountSyncCoordinator.shared.run(.signedIn, engine: e, service: service)
    }

    func bookSettlements(store: GameStore) async {
        guard !leasePaused, !store.isAdvancing, store.engine != nil else { return }
        await Repossessions.sync(store: store, service: service)
        let rows: [OnlineSettlementRow]
        do { rows = try await service.reserveSettlements(device: DeviceIdentity.current) } catch OnlineError.rejected(let why) {
            if Self.refused(why, key: "other_device") { pauseForLease() }
            return
        } catch { return }
        guard !rows.isEmpty else { return }
        let items: [OnlineSettlement] = rows.map { (r: OnlineSettlementRow) -> OnlineSettlement in
            OnlineSettlement(id: r.id, amount: r.amount, currency: r.currency, kind: r.kind, label: r.label, companyKey: r.companyKey,
                             units: r.units, unitPrice: r.unitPrice, meta: r.meta, accountAmount: r.accountAmount)
        }
        guard let done = store.act({ (e: inout GameEngine) -> [String] in e.bookOnlineSettlements(items) }) else { return }
        AwayLog.booked(rows.filter { done.contains($0.id) })
        if (try? await service.acknowledgeSettlements(done)) != nil { store.act { (e: inout GameEngine) in e.releaseAcknowledgedSettlements(done) } }
    }

    @discardableResult
    func receive(url: URL) -> Bool {
        guard let invite = InviteLink.value(from: url) else { return false }
        pendingInvite = invite
        UserDefaults.standard.set(invite, forKey: Self.inviteKey)
        return true
    }

    func dismissInvite() {
        pendingInvite = nil
        UserDefaults.standard.removeObject(forKey: Self.inviteKey)
    }
}
