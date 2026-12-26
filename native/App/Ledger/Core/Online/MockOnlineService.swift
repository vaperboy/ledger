import Foundation
import Businesses

actor MockOnlineService: OnlineService {
    private struct Report: Codable { var playerID: String; var reason: ReportReason; var note: String; var at: Date }

    private struct State: Codable {
        var account: OnlineAccount?
        var me: PlayerProfile?
        var friendIDs: [String] = []
        var incoming: [String: Date] = [:]
        var outgoing: [String: Date] = [:]
        var blocked: [String] = []
        var reports: [Report] = []
        var extra: [String: Data] = [:]
        var adultConfirmed: Bool?
        var linkRewardPaid: Bool?
        var cityStyles: [String: String]?
    }

    private let defaults: UserDefaults
    private let key: String
    private let latency: UInt64
    private var state: State
    private var adminBook = MockAdminBook()
    static let previewAdmin: Bool = {
        #if DEBUG
        return ProcessInfo.processInfo.arguments.contains("-mock-admin")
        #else
        return false
        #endif
    }()

    init(suiteName: String? = nil, key: String = "ledger.online.mock.v1", latencyMilliseconds: UInt64 = 350) {
        let defaults: UserDefaults = suiteName.flatMap { UserDefaults(suiteName: $0) } ?? .standard
        self.defaults = defaults
        self.key = key
        self.latency = latencyMilliseconds * 1_000_000
        if let data = defaults.data(forKey: key), let saved = try? JSONDecoder().decode(State.self, from: data) { state = saved } else { state = State() }
    }

    func currentAccount() async -> OnlineAccount? { state.account }

    func signIn(with provider: SignInProvider) async throws -> OnlineAccount {
        await pause()
        let existing: String? = state.account?.playerID ?? state.me?.id
        let account = OnlineAccount(playerID: existing ?? "me-" + UUID().uuidString.prefix(8).lowercased(), provider: provider, createdAt: state.account?.createdAt ?? Date())
        state.account = account
        save()
        return account
    }

    func accountStatus() async throws -> AccountStatus {
        await pause()
        try requireAccount()
        let adult: Bool = state.me != nil && state.adultConfirmed == true
        return AccountStatus(hasProfile: state.me != nil, adultConfirmed: adult, isAdmin: adult && Self.previewAdmin,
                             linkRewardGold: Self.linkRewardGold, linkRewardClaimed: state.linkRewardPaid == true)
    }

    func createProfile(adultConfirmed: Bool) async throws -> PlayerProfile {
        await pause()
        try requireAccount()
        guard adultConfirmed else { throw OnlineError.adultRequired }
        if state.me == nil, let account = state.account { createMyProfile(account) }
        state.adultConfirmed = true
        save()
        return try await myProfile()
    }

    func claimLinkReward() async throws -> LinkRewardResult {
        await pause()
        try requireAccount()
        guard state.me != nil, state.adultConfirmed == true else { throw OnlineError.notSignedIn }
        if state.linkRewardPaid == true { return LinkRewardResult(granted: false, gold: 0, reason: "already_claimed") }
        state.linkRewardPaid = true
        save()
        return LinkRewardResult(granted: true, gold: Self.linkRewardGold, reason: "granted")
    }

    static let linkRewardGold = 20

    func adminSnapshot() async throws -> AdminSnapshot {
        await pause()
        try requireAdmin()
        return AdminSnapshot(rules: adminBook.rules, confirmations: adminBook.confirmations, audit: Array(adminBook.audit.prefix(50)))
    }

    func adminSetRule(key: String, value: Double, reason: String) async throws {
        await pause()
        try requireAdmin()
        try adminBook.setRule(key: key, value: value, reason: reason)
    }

    func adminDecide(id: String, approve: Bool, reason: String) async throws {
        await pause()
        try requireAdmin()
        try adminBook.decide(id: id, approve: approve, reason: reason)
    }

    func adminAudit(before: Int?, limit: Int) async throws -> [AuditEntry] {
        try requireAdmin()
        return Array(adminBook.audit.filter { before == nil || $0.id < before! }.prefix(max(1, limit)))
    }

    func signOut() async { state.account = nil; save() }

    func deleteAccount() async throws {
        await pause()
        try requireAccount()
        state = State()
        save()
    }

    func exportMyData() async throws -> Data {
        await pause()
        try requireAccount()
        struct Export: Codable {
            var account: OnlineAccount?; var profile: PlayerProfile?; var friends: [String]; var incomingRequests: [String]
            var outgoingRequests: [String]; var blocked: [String]; var reportsFiled: Int
        }
        let out = Export(account: state.account, profile: state.me, friends: state.friendIDs, incomingRequests: Array(state.incoming.keys),
                         outgoingRequests: Array(state.outgoing.keys), blocked: state.blocked, reportsFiled: state.reports.count)
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        enc.dateEncodingStrategy = .iso8601
        return try enc.encode(out)
    }

    func myProfile() async throws -> PlayerProfile {
        try requireAccount()
        guard var me = state.me else { throw OnlineError.notSignedIn }
        me.relation = .you
        return me
    }

    func updateMyProfile(_ update: ProfileUpdate) async throws -> PlayerProfile {
        await pause()
        try requireAccount()
        guard var me = state.me else { throw OnlineError.notSignedIn }
        if let c = update.avatarColour { me.avatarColour = ((c % PlayerProfile.avatarColourCount) + PlayerProfile.avatarColourCount) % PlayerProfile.avatarColourCount }
        if let cc = update.countryCode { me.countryCode = cc }
        if let p = update.privacy { me.privacy = p }
        let behind: Bool = update.gameWeek.map { (w: Int) -> Bool in w < (me.gameWeek ?? 0) } ?? false
        if let c = update.companies, !behind { me.companies = c; me.companyCount = c.count }
        if let l = update.level { me.level = max(me.level ?? 0, l) }
        if let b = update.badges {
            let held: [String] = me.badges
            me.badges = Array((held + b.filter { (x: String) -> Bool in !held.contains(x) }).prefix(64))
        }
        if let w = update.gameWeek { me.gameWeek = max(me.gameWeek ?? 0, w) }
        if let icon = update.avatarIcon, AvatarCatalog.def(icon) != nil { me.avatarIcon = icon }
        if let look = update.avatarLook, ProfileLookCode.decode(look) != nil { me.avatarLook = look }
        state.me = me
        save()
        me.relation = .you
        return me
    }

    func usernameAvailable(_ name: String) async throws -> UsernameResult {
        await pause()
        try requireAccount()
        return verdict(name)
    }

    func claimUsername(_ name: String) async throws -> UsernameResult {
        await pause()
        try requireAccount()
        let result: UsernameResult = verdict(name)
        guard result == .ok, var me = state.me else { return result }
        me.displayName = ProfileRules.clean(name)
        state.me = me
        save()
        return .ok
    }

    private func verdict(_ name: String) -> UsernameResult {
        guard ProfileRules.problem(with: name) == nil else { return .invalid }
        let key: String = ProfileRules.clean(name).lowercased()
        if key == state.me?.displayName.lowercased() { return .ok }
        return .ok
    }

    func profile(id: String) async throws -> PlayerProfile {
        await pause()
        try requireAccount()
        if id == state.me?.id, state.account != nil { return try await myProfile() }
        throw OnlineError.notFound
    }

    func profile(code: String) async throws -> PlayerProfile {
        await pause()
        try requireAccount()
        let wanted: String = Self.normalise(code)
        guard wanted.count == 7 else { throw OnlineError.notFound }
        if let me = state.me, state.account != nil, Self.normalise(me.code) == wanted { throw OnlineError.cannotTargetYourself }
        throw OnlineError.notFound
    }

    func searchPlayers(query: String) async throws -> [PlayerProfile] {
        await pause()
        let q: String = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return [] }
        try requireAccount()
        return []
    }

    func friends() async throws -> FriendsOverview {
        await pause()
        try requireAccount()
        return FriendsOverview(friends: [], incoming: [], outgoing: [])
    }

    func sendFriendRequest(to playerID: String) async throws {
        await pause()
        try requireAccount()
        let p = try target(playerID)
        if state.blocked.contains(p.id) { throw OnlineError.blocked }
        if state.friendIDs.contains(p.id) { throw OnlineError.alreadyFriends }
        if state.incoming[p.id] != nil { state.incoming[p.id] = nil; state.friendIDs.append(p.id); save(); return }
        if state.outgoing[p.id] != nil { throw OnlineError.requestPending }
        state.outgoing[p.id] = Date()
        save()
    }

    func acceptFriendRequest(from playerID: String) async throws {
        await pause()
        try requireAccount()
        guard state.incoming[playerID] != nil else { throw OnlineError.notFound }
        state.incoming[playerID] = nil
        if !state.friendIDs.contains(playerID) { state.friendIDs.append(playerID) }
        save()
    }

    func declineFriendRequest(from playerID: String) async throws {
        await pause()
        try requireAccount()
        state.incoming[playerID] = nil
        save()
    }

    func cancelFriendRequest(to playerID: String) async throws {
        await pause()
        try requireAccount()
        state.outgoing[playerID] = nil
        save()
    }

    func removeFriend(_ playerID: String) async throws {
        await pause()
        try requireAccount()
        state.friendIDs.removeAll { $0 == playerID }
        save()
    }

    func blockPlayer(_ playerID: String) async throws {
        await pause()
        try requireAccount()
        let p = try target(playerID)
        state.friendIDs.removeAll { $0 == p.id }
        state.incoming[p.id] = nil
        state.outgoing[p.id] = nil
        if !state.blocked.contains(p.id) { state.blocked.append(p.id) }
        save()
    }

    func unblockPlayer(_ playerID: String) async throws {
        await pause()
        try requireAccount()
        state.blocked.removeAll { $0 == playerID }
        save()
    }

    func report(_ playerID: String, reason: ReportReason, note: String) async throws {
        await pause()
        try requireAccount()
        let p = try target(playerID)
        state.reports.append(Report(playerID: p.id, reason: reason, note: String(note.prefix(500)), at: Date()))
        save()
    }

    func extensionData(for key: String) -> Data? { state.extra[key] }

    func setExtensionData(_ data: Data?, for key: String) { state.extra[key] = data; save() }

    private func pause() async { if latency > 0 { try? await Task.sleep(nanoseconds: latency) } }

    private func requireAccount() throws { if state.account == nil { throw OnlineError.notSignedIn } }

    private func requireAdmin() throws {
        try requireAccount()
        guard Self.previewAdmin, state.adultConfirmed == true else { throw OnlineError.notAdmin }
    }

    private func target(_ id: String) throws -> PlayerProfile {
        if id == state.me?.id { throw OnlineError.cannotTargetYourself }
        throw OnlineError.notFound
    }

    private static func code(for id: String) -> String {
        let alphabet: [Character] = Array("ABCDEFGHJKLMNPQRSTUVWXYZ23456789")
        var h: UInt64 = 0xcbf29ce484222325
        for b in ("code:" + id).utf8 { h = (h ^ UInt64(b)) &* 0x100000001b3 }
        var chars: [Character] = []
        for _ in 0..<7 {
            h = h &* 6364136223846793005 &+ 1442695040888963407
            chars.append(alphabet[Int((h >> 33) % UInt64(alphabet.count))])
        }
        return String(chars[0..<3]) + "-" + String(chars[3..<7])
    }

    private static func normalise(_ code: String) -> String { String(code.uppercased().filter { $0.isLetter || $0.isNumber }) }

    private func save() {
        if let data = try? JSONEncoder().encode(state) { defaults.set(data, forKey: key) }
    }

    private func createMyProfile(_ account: OnlineAccount) {
        let region: String = Locale.current.region?.identifier ?? "NO"
        let digits: String = String(account.playerID.suffix(4))
        state.me = PlayerProfile(id: account.playerID, code: Self.code(for: account.playerID), displayName: "Player " + digits.uppercased(), avatarColour: 0,
                                 countryCode: region == "GB" ? "UK" : region, level: 1, badges: [], privacy: .everyone, companyCount: 0, companies: [],
                                 gameWeek: nil, tradesCompleted: 0, relation: .you)
    }
}

extension MockOnlineService {
    func heartbeat() async throws -> WorldPulse {
        WorldPulse(online: 1, players: 1)
    }

    func registerDevice(_ device: String) async throws {}

    func friendActivity() async throws -> FriendActivity {
        try requireAccount()
        return FriendActivity(activity: [], presence: [])
    }

    func pendingSettlements() async throws -> [OnlineSettlementRow] { await MockMarketBook.shared.pending() }

    func acknowledgeSettlements(_ ids: [String]) async throws { await MockMarketBook.shared.acknowledge(ids) }
}

extension MockOnlineService {
    func cityStyle(place: String, style: String) async throws {
        await pause()
        var styles: [String: String] = state.cityStyles ?? [:]
        styles[place] = style
        state.cityStyles = styles
        save()
    }

    func cityBrowse(country: String, city: String) async throws -> CityBrowseRead {
        let town: String = "\(country).\(city)."
        let styles: [(key: String, value: String)] = (state.cityStyles ?? [:]).filter { $0.key.hasPrefix(town) }.sorted { $0.key < $1.key }
        guard !styles.isEmpty else { throw OnlineError.offline }
        let holders: [CityBrowseRead.Holder] = styles.map { CityBrowseRead.Holder(placeID: $0.key, name: state.me?.displayName, mine: true, tenure: "own", style: $0.value) }
        return CityBrowseRead(areas: [], holders: holders)
    }
}
