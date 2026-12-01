import Foundation
import Businesses

/// Messages for the refusals of the player-group functions on the server.
enum AssociationWireText {
    static let alreadyMember = "This company is already in a group."
    static let notEligible = "Your company does not fit this group's trade or country."
    static let gone = "That group or application is gone. Pull to refresh."

    static func message(_ key: String, _ amount: String) -> String? {
        switch key {
        case "invalid_group": return "Check the group's name and rules."
        case "too_many_groups": return "You can lead three groups at a time."
        case "level_too_low": return "Your player level is below what this group asks."
        case "approval_needed": return "The leader has to accept you first. Send an application."
        case "already_member": return alreadyMember
        case "invalid_application", "invalid_company": return "Check the company and the note, then try again."
        case "too_many_applications": return "You have ten applications waiting. Wait for answers first."
        case "removed_until": return "This group removed your company. It can join again later."
        default: return nil
        }
    }

    /// The same server key means something else elsewhere in the app, so group calls restate the two that clash.
    static func friendly(_ error: Error) -> Error {
        guard let e = error as? OnlineError else { return error }
        switch e {
        case .notFound: return OnlineError.rejected(gone)
        case .rejected(let text) where text == "The winner is no longer eligible for the office.": return OnlineError.rejected(notEligible)
        default: return error
        }
    }

    static func text(_ error: Error) -> String {
        (friendly(error) as? OnlineError)?.errorDescription ?? "That did not work. Try again."
    }
}

/// One group as the server sends it: the group itself, how many companies belong, and how many of those are the caller's.
private struct WireClub: Decodable {
    var club: AssociationClub
    var members: Int
    var mine: Int

    private enum Keys: String, CodingKey { case members, mine }

    init(from decoder: Decoder) throws {
        club = try decoder.singleValueContainer().decode(AssociationClub.self)
        let c = try decoder.container(keyedBy: Keys.self)
        members = try c.decodeIfPresent(Int.self, forKey: .members) ?? 0
        mine = try c.decodeIfPresent(Int.self, forKey: .mine) ?? 0
    }
}

private struct WireMember: Decodable {
    var id: String
    var profile: PlayerProfile
    var line: String?
}

private struct WireApplication: Decodable {
    var id: String
    var profile: PlayerProfile
    var companyKey: String
    var companyName: String
    var tradeName: String
    var note: String
    var sentAt: Double?
}

private struct WireOwnApplication: Decodable {
    var id: String
    var clubID: String
    var companyKey: String
    var status: GroupApplicationStatus
}

private struct WireAnswer: Decodable {
    var status: String
    var id: String?
}

/// Player groups kept on the server: every group, member and application is a real player's. The async calls read lists into a
/// cache and the screens read the cache, so nothing waits on the network while drawing.
final class SupabaseAssociationService: AssociationService, @unchecked Sendable {
    private let online: SupabaseOnlineService
    private let decoder: JSONDecoder = SupabaseWire.makeDecoder()
    private let lock = NSLock()

    private var me = ""
    private var state: AssociationStatus = .loading
    private var clubs: [String: AssociationClub] = [:]
    private var counts: [String: (members: Int, mine: Int)] = [:]
    private var rows: [String: [AssociationMemberRow]] = [:]
    private var waiting: [String: [GroupApplication]] = [:]
    private var own: [GroupApplication] = []
    private var detail: [String: AssociationStatus] = [:]

    init(online: SupabaseOnlineService) { self.online = online }

    var isLive: Bool { true }
    var meID: String { lock.withLock { () -> String in me } }
    var status: AssociationStatus { lock.withLock { () -> AssociationStatus in state } }

    func detailStatus(of club: AssociationClub) -> AssociationStatus { lock.withLock { () -> AssociationStatus in detail[club.id] ?? .loading } }

    // MARK: Reading the cache

    func groups() -> [AssociationClub] {
        lock.withLock { () -> [AssociationClub] in
            clubs.values.sorted { (a: AssociationClub, b: AssociationClub) -> Bool in a.name.localizedCaseInsensitiveCompare(b.name) == .orderedAscending }
        }
    }

    func memberCount(of club: AssociationClub) -> Int {
        lock.withLock { () -> Int in
            if let c = counts[club.id] { return max(0, c.members - c.mine) }
            return (rows[club.id] ?? []).filter { (r: AssociationMemberRow) -> Bool in r.id != me }.count
        }
    }

    func members(of club: AssociationClub) -> [AssociationMemberRow] {
        lock.withLock { () -> [AssociationMemberRow] in
            let held: Int = counts[club.id]?.mine ?? 0
            // The page lists your own companies as "You", so your row stays only when you lead a group that none of your companies is in.
            return (rows[club.id] ?? []).filter { (r: AssociationMemberRow) -> Bool in r.id != me || (club.ownerID == me && held == 0) }
        }
    }

    func applications(for club: AssociationClub) -> [GroupApplication] { lock.withLock { () -> [GroupApplication] in waiting[club.id] ?? [] } }

    func myApplication(to club: AssociationClub, companyKey: String) -> GroupApplication? {
        lock.withLock { () -> GroupApplication? in own.first { (a: GroupApplication) -> Bool in a.clubID == club.id && a.companyKey == companyKey } }
    }

    // Writes go through the async calls below; these only keep the protocol whole.
    func save(_ club: AssociationClub) {}
    func decide(_ application: GroupApplication, accept: Bool) {}

    func apply(to club: AssociationClub, as applicant: GroupApplicant) -> GroupApplication {
        GroupApplication(id: "", clubID: club.id, applicantID: meID, applicantName: applicant.name, level: applicant.level, countryCode: applicant.countryCode,
                         companyKey: applicant.companyKey, companyName: applicant.companyName, note: applicant.note, status: .pending, sentAt: Date().timeIntervalSince1970)
    }

    // MARK: Reading the server

    func refresh(query: String) async {
        let known: Bool = lock.withLock { () -> Bool in !clubs.isEmpty }
        if !known { lock.withLock { state = .loading } }
        guard let uid = await online.signedInUserID() else {
            lock.withLock { state = .signedOut }
            return
        }
        do {
            let found: [WireClub] = try decode([WireClub].self, try await call("search_groups", ["p_query": query]))
            let sent: [WireOwnApplication]? = try? decode([WireOwnApplication].self, try await call("my_group_applications"))
            lock.withLock {
                me = uid
                if query.trimmingCharacters(in: .whitespaces).isEmpty { clubs = [:] }
                for w in found {
                    clubs[w.club.id] = w.club
                    counts[w.club.id] = (members: w.members, mine: w.mine)
                }
                if let sent {
                    own = sent.map { (a: WireOwnApplication) -> GroupApplication in
                        GroupApplication(id: a.id, clubID: a.clubID, applicantID: uid, applicantName: "", level: nil, countryCode: "", companyKey: a.companyKey,
                                         companyName: "", note: "", status: a.status, sentAt: 0)
                    }
                }
                state = .ready
            }
        } catch {
            let why: String = AssociationWireText.text(error)
            lock.withLock { state = .failed(why) }
        }
    }

    func refreshDetail(of club: AssociationClub) async {
        let leading: Bool = lock.withLock { () -> Bool in !me.isEmpty && club.ownerID == me }
        do {
            let list: [WireMember] = try decode([WireMember].self, try await call("club_members", ["p_club": club.id]))
            var asked: [GroupApplication]?
            if leading {
                let wire: [WireApplication] = try decode([WireApplication].self, try await call("group_applications", ["p_club": club.id]))
                asked = wire.map { (a: WireApplication) -> GroupApplication in
                    GroupApplication(id: a.id, clubID: club.id, applicantID: a.profile.id, applicantName: a.profile.displayName, level: a.profile.level,
                                     countryCode: a.profile.countryCode, companyKey: a.companyKey, companyName: a.companyName, note: a.note, status: .pending,
                                     sentAt: a.sentAt ?? 0)
                }
            }
            lock.withLock {
                rows[club.id] = list.map { (m: WireMember) -> AssociationMemberRow in AssociationMemberRow(id: m.id, profile: m.profile, line: m.line) }
                if counts[club.id] == nil {
                    counts[club.id] = (members: list.filter { (m: WireMember) -> Bool in m.id != club.ownerID }.count, mine: 0)
                }
                if let asked { waiting[club.id] = asked }
                detail[club.id] = .ready
            }
        } catch {
            let why: String = AssociationWireText.text(error)
            lock.withLock { detail[club.id] = .failed(why) }
        }
    }

    // MARK: Changing things

    func createGroup(_ club: AssociationClub) async throws -> AssociationClub {
        try keep(try await call("create_player_group", rules(club)))
    }

    func updateGroup(_ club: AssociationClub) async throws -> AssociationClub {
        var params: [String: Any] = rules(club)
        params["p_club"] = club.id
        return try keep(try await call("update_group_rules", params))
    }

    func sendApplication(to club: AssociationClub, as applicant: GroupApplicant) async throws -> GroupApplication {
        let params: [String: Any] = ["p_club": club.id, "p_company_key": applicant.companyKey, "p_company_name": String(applicant.companyName.prefix(40)),
                                     "p_trade": String(applicant.tradeName.prefix(40)), "p_region": applicant.countryCode, "p_note": String(applicant.note.prefix(200))]
        let box = WriteBox<WireAnswer>()
        let spec = WriteSpec(op: "apply_to_group", args: params, label: "Apply to \(club.name)", scope: "group:\(club.id):\(applicant.companyKey)",
                             needsLiveLink: true, expiresAt: nil)
        let result: WriteResult = await OnlineActions.shared.perform(spec) { (_: String) -> Bool in
            box.value = try self.decode(WireAnswer.self, try await self.call("apply_to_group", params))
            return false
        }
        if case .rolledBack(let why) = result { throw OnlineError.rejected(why) }
        guard let answer: WireAnswer = box.value else { throw OnlineError.offline }
        let status: GroupApplicationStatus = GroupApplicationStatus(rawValue: answer.status) ?? .accepted
        let sent = GroupApplication(id: answer.id ?? "", clubID: club.id, applicantID: meID, applicantName: applicant.name, level: applicant.level,
                                    countryCode: applicant.countryCode, companyKey: applicant.companyKey, companyName: applicant.companyName, note: applicant.note,
                                    status: status, sentAt: Date().timeIntervalSince1970)
        lock.withLock {
            own.removeAll { (a: GroupApplication) -> Bool in a.clubID == club.id && a.companyKey == applicant.companyKey }
            own.append(sent)
        }
        return sent
    }

    func answerApplication(_ application: GroupApplication, accept: Bool) async throws {
        _ = try await call("decide_group_application", ["p_application": application.id, "p_accept": accept])
        lock.withLock { waiting[application.clubID]?.removeAll { (a: GroupApplication) -> Bool in a.id == application.id } }
    }

    func enterGroup(_ club: AssociationClub, companyKey: String, trade: String, city: String, region: String) async throws {
        // A founding trade group is created on the server the first time a company of that trade and country asks for it.
        if club.ownerID == nil, club.id.hasPrefix("tr.") { _ = try await call("clubs_for_company", ["p_trade": trade, "p_region": region]) }
        let params: [String: Any] = ["p_club": club.id, "p_company_key": companyKey, "p_trade": trade, "p_city": String(city.prefix(60)), "p_region": region]
        do {
            _ = try keep(try await call("join_club", params))
        } catch let e as OnlineError where e == .rejected(AssociationWireText.alreadyMember) {
            // The server may still hold a membership the game has ended, such as after a removal: the same group counts as joined, another is left first.
            let current: WireClub? = try? decode(WireClub?.self, try await call("my_club", ["p_company_key": companyKey]))
            if current?.club.id == club.id { return }
            _ = try await call("leave_club", ["p_company_key": companyKey])
            _ = try keep(try await call("join_club", params))
        }
    }

    func exitGroup(companyKey: String) async throws {
        _ = try await call("leave_club", ["p_company_key": companyKey])
        lock.withLock { own.removeAll { (a: GroupApplication) -> Bool in a.companyKey == companyKey && a.status == .accepted } }
    }

    // MARK: Helpers

    private func rules(_ club: AssociationClub) -> [String: Any] {
        func optional(_ s: String?) -> Any { if let s { return s }; return NSNull() }
        return ["p_name": club.name, "p_trade": optional(club.tradeName), "p_region": optional(club.region), "p_dues": club.monthlyFee,
                "p_standards": club.standards.map { (s: AssociationStandard) -> String in s.rawValue }, "p_min_level": club.minLevel ?? 0,
                "p_needs_approval": club.needsApproval ?? false, "p_commitment": optional(club.commitment)]
    }

    /// Stores the group the server answered with, so the screens show the saved rules at once.
    private func keep(_ data: Data) throws -> AssociationClub {
        let w: WireClub = try decode(WireClub.self, data)
        lock.withLock {
            clubs[w.club.id] = w.club
            counts[w.club.id] = (members: w.members, mine: w.mine)
        }
        return w.club
    }

    private func call(_ name: String, _ params: [String: Any] = [:]) async throws -> Data {
        do { return try await online.rpcData(name, params) } catch { throw AssociationWireText.friendly(error) }
    }

    private func decode<T: Decodable>(_ type: T.Type, _ data: Data) throws -> T {
        do { return try decoder.decode(type, from: data) } catch { throw OnlineError.offline }
    }
}
