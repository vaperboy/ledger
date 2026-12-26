import Foundation

struct HTTPReply: Sendable {
    var data: Data
    var status: Int
    var retryAfter: Double?
}

protocol HTTPTransport: Sendable {
    func send(_ request: URLRequest) async throws -> (Data, Int)
    func reply(_ request: URLRequest) async throws -> HTTPReply
}

extension HTTPTransport {
    func reply(_ request: URLRequest) async throws -> HTTPReply {
        let (data, status) = try await send(request)
        return HTTPReply(data: data, status: status, retryAfter: nil)
    }
}

extension URLSession: HTTPTransport {
    func send(_ request: URLRequest) async throws -> (Data, Int) {
        let (data, response) = try await self.data(for: request)
        return (data, (response as? HTTPURLResponse)?.statusCode ?? 0)
    }

    func reply(_ request: URLRequest) async throws -> HTTPReply {
        let (data, response) = try await self.data(for: request)
        let http = response as? HTTPURLResponse
        return HTTPReply(data: data, status: http?.statusCode ?? 0, retryAfter: http?.value(forHTTPHeaderField: "Retry-After").flatMap { Double($0) })
    }
}

actor SupabaseOnlineService: OnlineService {
    private let base: URL
    private let apiKey: String
    private let tokens: any IdentityTokenProvider
    private let transport: any HTTPTransport
    private let decoder: JSONDecoder = SupabaseWire.makeDecoder()
    private var pendingSwitch: (session: SupabaseSession, game: String?)?
    private var switchedGame: String?
    private let attestor = AppAttestClient()

    init(baseURL: URL, apiKey: String, tokens: any IdentityTokenProvider, transport: any HTTPTransport = URLSession.shared) {
        self.base = baseURL; self.apiKey = apiKey; self.tokens = tokens; self.transport = transport
    }

    nonisolated var createsAccountsItself: Bool { true }

    func holdsAccount() async -> Bool { await tokens.holdsAccount() }

    func holdsSession() async -> Bool { await tokens.currentUserID() != nil }

    func currentAccount() async -> OnlineAccount? { try? await startSession(createIfMissing: false) }

    func startSession(createIfMissing: Bool) async throws -> OnlineAccount {
        account(from: try await tokens.establish(createIfMissing: createIfMissing))
    }

    func signIn(with provider: SignInProvider) async throws -> OnlineAccount {
        account(from: try await tokens.link(provider))
    }

    func link(_ request: SignInRequest) async throws -> OnlineAccount {
        switch request {
        case .apple(let idToken, let nonce):
            let linked: OnlineAccount = account(from: try await tokens.linkApple(idToken: idToken, nonce: nonce))
            await sendAppleCode()
            return linked
        case .google: return account(from: try await tokens.link(.google))
        }
    }

    func signInOptions() async -> [SignInProvider] {
        guard let on = await tokens.enabledProviders(), on.contains(.apple) else { return [] }
        return [.apple, .google].filter { (p: SignInProvider) -> Bool in on.contains(p) }
    }

    func prepareSwitch(_ request: SignInRequest) async throws -> AccountSwitchOffer {
        if let old = pendingSwitch { await tokens.release(old.session) }
        pendingSwitch = nil
        let session: SupabaseSession = try await tokens.signInExisting(request)
        let name: String? = (try? decode(PlayerProfile.self, try await raw(path: "/rest/v1/rpc/view_profile", method: "POST", body: Data("{}".utf8), as: session)))?.displayName
        let game: String?
        do { game = try await savedGame(as: session) } catch {
            await tokens.release(session)
            throw error
        }
        pendingSwitch = (session, game)
        return AccountSwitchOffer(provider: request.provider, playerID: session.userID, name: name, savedGame: game.map(AccountGameCodec.described))
    }

    func completeSwitch() async throws -> OnlineAccount {
        guard let held = pendingSwitch else { throw OnlineError.notSignedIn }
        pendingSwitch = nil
        await tokens.adopt(held.session)
        switchedGame = held.game
        await sendAppleCode()
        return account(from: held.session)
    }

    func cancelSwitch() async {
        guard let held = pendingSwitch else { return }
        pendingSwitch = nil
        await tokens.release(held.session)
    }

    func accountGame() async throws -> String? {
        if let game = switchedGame { switchedGame = nil; return game }
        return try await savedGame(as: try await liveSession())
    }

    func saveAccountGame(_ text: String) async throws {
        let me: String = try await liveSession().userID
        let stamp: String = ISO8601DateFormatter().string(from: Date())
        let body: Data = try JSONSerialization.data(withJSONObject: ["user_id": me, "slot": Self.gameSlot, "payload": text, "version": 1, "updated_at": stamp])
        _ = try await raw(path: "/rest/v1/save_blobs", method: "POST", query: [URLQueryItem(name: "on_conflict", value: "user_id,slot")], body: body,
                          prefer: "resolution=merge-duplicates,return=minimal")
    }

    func deletionPreview() async throws -> DeletionPreview { try decode(DeletionPreview.self, try await rpcData("account_deletion_preview")) }

    private static let gameSlot: Int = 0

    private func savedGame(as session: SupabaseSession) async throws -> String? {
        struct Row: Decodable { var payload: String }
        let query: [URLQueryItem] = [URLQueryItem(name: "select", value: "payload"), URLQueryItem(name: "user_id", value: "eq." + session.userID),
                                     URLQueryItem(name: "slot", value: "eq.\(Self.gameSlot)")]
        let rows: [Row] = try decode([Row].self, try await raw(path: "/rest/v1/save_blobs", method: "GET", query: query, as: session))
        return rows.first?.payload
    }

    private func raw(path: String, method: String, query: [URLQueryItem] = [], body: Data? = nil, as session: SupabaseSession) async throws -> Data {
        let (data, status) = try await exchange(path: path, method: method, query: query, body: body, token: session.accessToken, prefer: nil, extra: [:])
        guard (200..<300).contains(status) else { throw SupabaseWire.mapError(status: status, body: data) }
        return data
    }

    private func account(from session: SupabaseSession) -> OnlineAccount {
        OnlineAccount(playerID: session.userID, provider: session.provider, createdAt: session.createdAt)
    }

    func accountStatus() async throws -> AccountStatus { try decode(AccountStatus.self, try await rpcData("account_status")) }

    func onlineAccess() async throws -> OnlineAccess { try decode(OnlineAccess.self, try await rpcData("online_access", read: true)) }

    func launchStatus(build: Int) async throws -> LaunchStatus {
        try decode(LaunchStatus.self, try await rpcData("launch_status", ["p_build": build], read: true))
    }

    func reportCrash(_ report: CrashReport) async throws {
        _ = try await rpcData("report_crash", [
            "p_build": report.build, "p_version": report.version, "p_os": report.os, "p_device": report.device,
            "p_kind": report.kind, "p_signature": report.signature, "p_summary": report.summary,
        ])
    }

    func trackEvents(_ events: [AnalyticsEvent]) async throws {
        _ = try await rpcData("track_events", ["batch": events.map(\.wire)])
    }

    func verifyDevice() async {
        guard let session: SupabaseSession = try? await liveSession() else { return }
        _ = try? await attestor.renew(userID: session.userID, call: attestCall(token: session.accessToken))
    }

    private func attestCall(token: String) -> AttestCall {
        { [self] (fields: [String: String]) -> AttestReply in
            let body: Data = try JSONSerialization.data(withJSONObject: fields)
            let (data, status) = try await exchange(path: "/functions/v1/attest", method: "POST", query: [], body: body, token: token, prefer: nil, extra: [:])
            return AttestReply(status: status, body: data)
        }
    }

    private static func refusedAsUnattested(_ data: Data) -> Bool {
        ((try? JSONSerialization.jsonObject(with: data)) as? [String: Any])?["message"] as? String == "attest_required"
    }

    func createProfile(adultConfirmed: Bool) async throws -> PlayerProfile {
        try await profileRPC("ensure_profile", ["p_adult_confirmed": adultConfirmed])
    }

    func claimLinkReward() async throws -> LinkRewardResult { try decode(LinkRewardResult.self, try await rpcData("claim_link_reward")) }

    func signOut() async {}

    private func sendAppleCode() async {
        guard let code = AppleAuthCode.take() else { return }
        _ = try? await functionData("apple-revoke", ["action": "store", "code": code])
    }

    func deleteAccount() async throws {
        _ = try? await functionData("apple-revoke", ["action": "revoke"])
        _ = try await rpcData("delete_my_account")
        await tokens.discard()
    }

    func exportMyData() async throws -> Data { try await rpcData("export_my_data") }

    func myProfile() async throws -> PlayerProfile { try await profileRPC("view_profile", [:]) }

    func updateMyProfile(_ update: ProfileUpdate) async throws -> PlayerProfile {
        var fields: [String: Any] = [:]
        if let colour = update.avatarColour { fields["p_avatar_colour"] = max(0, min(PlayerProfile.avatarColourCount - 1, colour)) }
        if let country = update.countryCode { fields["p_country_code"] = country.uppercased() }
        if let privacy = update.privacy { fields["p_privacy"] = SupabaseWire.privacyWire(privacy) }
        if let icon = update.avatarIcon { fields["p_avatar_icon"] = icon }
        if !fields.isEmpty { _ = try await rpcData("update_my_profile", fields) }
        if let look = update.avatarLook { _ = try? await rpcData("update_my_profile", ["p_avatar_look": look]) }
        if update.level != nil || update.badges != nil || update.gameWeek != nil || update.companies != nil {
            struct Args: Encodable {
                var p_level: Int?; var p_badges: [String]?; var p_game_week: Int?; var p_companies: [OnlineCompany]?
            }
            let args = Args(p_level: update.level, p_badges: update.badges, p_game_week: update.gameWeek, p_companies: update.companies)
            _ = try await raw(path: "/rest/v1/rpc/share_progress", method: "POST", body: try SupabaseWire.makeEncoder().encode(args))
        }
        return try await myProfile()
    }

    func usernameAvailable(_ name: String) async throws -> UsernameResult {
        guard ProfileRules.problem(with: name) == nil else { return .invalid }
        return try usernameResult(try await rpcData("username_available", ["p_username": ProfileRules.clean(name)]))
    }

    func claimUsername(_ name: String) async throws -> UsernameResult {
        guard ProfileRules.problem(with: name) == nil else { return .invalid }
        return try usernameResult(try await rpcData("claim_username", ["p_username": ProfileRules.clean(name)]))
    }

    private func usernameResult(_ data: Data) throws -> UsernameResult {
        let word: String = try JSONDecoder().decode(String.self, from: data)
        return UsernameResult(rawValue: word) ?? .invalid
    }

    func profile(id: String) async throws -> PlayerProfile { try await profileRPC("view_profile", ["p_id": id]) }
    func profile(code: String) async throws -> PlayerProfile { try await profileRPC("profile_by_code", ["p_code": code]) }

    func searchPlayers(query: String) async throws -> [PlayerProfile] {
        let data: Data = try await rpcData("search_players", ["p_query": query])
        return try decode([PlayerProfile].self, data)
    }

    func friends() async throws -> FriendsOverview { try decode(FriendsOverview.self, try await rpcData("my_friends")) }

    func sendFriendRequest(to playerID: String) async throws { _ = try await rpcData("send_friend_request", ["p_target": playerID]) }
    func acceptFriendRequest(from playerID: String) async throws { _ = try await rpcData("accept_friend_request", ["p_from": playerID]) }

    func declineFriendRequest(from playerID: String) async throws {
        try await deleteFriendship(requester: playerID, addressee: try await liveSession().userID, status: "pending")
    }

    func cancelFriendRequest(to playerID: String) async throws {
        try await deleteFriendship(requester: try await liveSession().userID, addressee: playerID, status: "pending")
    }

    func removeFriend(_ playerID: String) async throws {
        let me: String = try await liveSession().userID
        _ = try await raw(path: "/rest/v1/friendships", method: "DELETE",
                          query: [SupabaseWire.pairFilter(me, playerID), URLQueryItem(name: "status", value: "eq.accepted")], prefer: "return=minimal")
    }

    func blockPlayer(_ playerID: String) async throws {
        let me: String = try await liveSession().userID
        if me == playerID { throw OnlineError.cannotTargetYourself }
        _ = try await raw(path: "/rest/v1/blocks", method: "POST", body: try JSONSerialization.data(withJSONObject: ["blocker_id": me, "blocked_id": playerID]),
                          prefer: "resolution=ignore-duplicates,return=minimal")
    }

    func unblockPlayer(_ playerID: String) async throws {
        let me: String = try await liveSession().userID
        _ = try await raw(path: "/rest/v1/blocks", method: "DELETE",
                          query: [URLQueryItem(name: "blocker_id", value: "eq." + me), URLQueryItem(name: "blocked_id", value: "eq." + playerID)],
                          prefer: "return=minimal")
    }

    func report(_ playerID: String, reason: ReportReason, note: String) async throws {
        let me: String = try await liveSession().userID
        if me == playerID { throw OnlineError.cannotTargetYourself }
        let body: [String: Any] = ["reporter_id": me, "target_id": playerID, "reason": reason.rawValue, "note": String(note.prefix(500))]
        _ = try await raw(path: "/rest/v1/reports", method: "POST", body: try JSONSerialization.data(withJSONObject: body), prefer: "return=minimal")
    }

    func reportAuthor(_ author: ContentAuthor, reason: ReportReason, note: String) async throws {
        if author.isPlayer { return try await report(author.ref, reason: reason, note: note) }
        _ = try await rpcData("report_author", ["p_kind": author.kind.rawValue, "p_ref": author.ref, "p_reason": reason.rawValue, "p_note": String(note.prefix(500))])
    }

    func blockAuthor(_ author: ContentAuthor) async throws {
        if author.isPlayer { return try await blockPlayer(author.ref) }
        _ = try await rpcData("block_author", ["p_kind": author.kind.rawValue, "p_ref": author.ref])
    }

    func heartbeat() async throws -> WorldPulse {
        let sent = Date()
        let pulse: WorldPulse = try decode(WorldPulse.self, try await rpcData("heartbeat", read: true))
        if let now = pulse.now { await OnlineLink.shared.sample(serverNow: now, sentAt: sent, receivedAt: Date()) }
        return pulse
    }

    func registerDevice(_ device: String) async throws { _ = try await rpcData("register_device", ["p_device": device]) }

    func friendActivity() async throws -> FriendActivity { try decode(FriendActivity.self, try await rpcData("friend_activity", ["p_limit": 40], read: true)) }

    func pendingSettlements() async throws -> [OnlineSettlementRow] { try decode([OnlineSettlementRow].self, try await rpcData("pending_settlements", read: true)) }

    func acknowledgeSettlements(_ ids: [String]) async throws {
        guard !ids.isEmpty else { return }
        _ = try await rpcData("ack_settlements", ["p_ids": ids])
    }

    private func deleteFriendship(requester: String, addressee: String, status: String) async throws {
        _ = try await raw(path: "/rest/v1/friendships", method: "DELETE",
                          query: [URLQueryItem(name: "requester_id", value: "eq." + requester), URLQueryItem(name: "addressee_id", value: "eq." + addressee),
                                  URLQueryItem(name: "status", value: "eq." + status)], prefer: "return=minimal")
    }

    func decode<T: Decodable>(_ type: T.Type, _ data: Data) throws -> T {
        do { return try decoder.decode(type, from: data) } catch { throw SupabaseWire.isBlankReply(data) ? OnlineError.notAvailable : OnlineError.busy }
    }

    private func profileRPC(_ name: String, _ params: [String: Any]) async throws -> PlayerProfile {
        try decode(PlayerProfile.self, try await rpcData(name, params))
    }

    func rpcData(_ name: String, _ params: [String: Any] = [:], key: String? = nil, read: Bool = false) async throws -> Data {
        var extra: [String: String] = ["X-Ledger-Class": read ? "read" : "write"]
        if let key { extra["X-Ledger-Key"] = key }
        do {
            return try await raw(path: "/rest/v1/rpc/" + name, method: "POST", body: try JSONSerialization.data(withJSONObject: params), extra: extra)
        } catch OnlineError.notSignedIn {
            await AccountGate.shared.refused(call: name, op: params["p_op"] as? String)
            throw OnlineError.notSignedIn
        }
    }

    func publicData(_ name: String, _ params: [String: Any]) async throws -> Data {
        let req: URLRequest = SupabaseWire.request(base: base, path: "/rest/v1/rpc/" + name, method: "POST", body: try JSONSerialization.data(withJSONObject: params),
                                                   apiKey: apiKey, extra: ["X-Ledger-Class": "read"])
        let reply: HTTPReply = try await transport.reply(req)
        guard (200..<300).contains(reply.status) else { throw SupabaseWire.mapError(status: reply.status, body: reply.data) }
        return reply.data
    }

    func functionData(_ name: String, _ params: [String: Any]) async throws -> Data {
        try await raw(path: "/functions/v1/" + name, method: "POST", body: try JSONSerialization.data(withJSONObject: params))
    }

    func storageData(_ method: String, path: String, body: Data? = nil, contentType: String? = nil) async throws -> Data {
        var extra: [String: String] = ["X-Ledger-Class": method == "GET" ? "read" : "write", "Accept": "*/*"]
        if let contentType { extra["Content-Type"] = contentType }
        return try await raw(path: "/storage/v1/object" + path, method: method, body: body, extra: extra)
    }

    func signedInUserID() async -> String? { try? await liveSession().userID }

    func tableData(_ table: String, query: [URLQueryItem]) async throws -> Data {
        try await raw(path: "/rest/v1/" + table, method: "GET", query: query)
    }

    private func liveSession() async throws -> SupabaseSession { try await tokens.validSession() }

    private func raw(path: String, method: String, query: [URLQueryItem] = [], body: Data? = nil, prefer: String? = nil, extra: [String: String] = [:]) async throws -> Data {
        do {
            return try await answered(path: path, method: method, query: query, body: body, prefer: prefer, extra: extra)
        } catch {
            Analytics.report(failure: error, path: path)
            throw error
        }
    }

    private func answered(path: String, method: String, query: [URLQueryItem], body: Data?, prefer: String?, extra: [String: String]) async throws -> Data {
        let session: SupabaseSession = try await liveSession()
        var token: String = session.accessToken
        var (data, status) = try await exchange(path: path, method: method, query: query, body: body, token: token, prefer: prefer, extra: extra)
        if status == 401 {
            token = try await tokens.renewed(rejected: session).accessToken
            (data, status) = try await exchange(path: path, method: method, query: query, body: body, token: token, prefer: prefer, extra: extra)
        }
        if status == 400, Self.refusedAsUnattested(data), !path.hasPrefix("/functions/v1/attest") {
            try await attestor.renew(userID: session.userID, call: attestCall(token: token))
            (data, status) = try await exchange(path: path, method: method, query: query, body: body, token: token, prefer: prefer, extra: extra)
        }
        guard (200..<300).contains(status) else { throw SupabaseWire.mapError(status: status, body: data) }
        return data
    }

    private func exchange(path: String, method: String, query: [URLQueryItem], body: Data?, token: String, prefer: String?, extra: [String: String]) async throws -> (Data, Int) {
        let req: URLRequest = SupabaseWire.request(base: base, path: path, method: method, query: query, body: body, apiKey: apiKey,
                                                   accessToken: token, prefer: prefer, extra: extra)
        let reply: HTTPReply = try await transport.reply(req)
        return (reply.data, reply.status)
    }
}
