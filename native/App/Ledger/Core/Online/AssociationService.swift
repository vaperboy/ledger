import Foundation
import GameCore
import Businesses
import Simulation

struct AssociationMemberRow: Identifiable, Equatable {
    var id: String
    var profile: PlayerProfile
    var line: String?
}

enum GroupApplicationStatus: String, Codable { case pending, accepted, declined }

/// One player's request to join a player group with one of their companies.
struct GroupApplication: Identifiable, Codable, Equatable {
    var id: String
    var clubID: String
    var applicantID: String
    var applicantName: String
    var level: Int?
    var countryCode: String
    var companyKey: String
    var companyName: String
    var note: String
    var status: GroupApplicationStatus
    var sentAt: Double
}

/// Who is applying: the signed-in player and the company they would join with.
struct GroupApplicant {
    var name: String
    var level: Int
    var countryCode: String
    var companyKey: String
    var companyName: String
    var note: String
    var tradeName: String = ""
}

/// Whether the group lists on screen are ready, still coming, or could not be loaded.
enum AssociationStatus: Equatable {
    case ready, loading, signedOut
    case failed(String)
}

protocol AssociationService: AnyObject {
    var meID: String { get }
    func members(of club: AssociationClub) -> [AssociationMemberRow]
    /// Player-created groups, including the ones this player leads.
    func groups() -> [AssociationClub]
    func save(_ club: AssociationClub)
    func applications(for club: AssociationClub) -> [GroupApplication]
    func decide(_ application: GroupApplication, accept: Bool)
    func myApplication(to club: AssociationClub, companyKey: String) -> GroupApplication?
    func apply(to club: AssociationClub, as applicant: GroupApplicant) -> GroupApplication

    /// True when groups, members and applications come from real players on the server.
    var isLive: Bool { get }
    var status: AssociationStatus { get }
    func detailStatus(of club: AssociationClub) -> AssociationStatus
    /// Members other than this player's own companies.
    func memberCount(of club: AssociationClub) -> Int
    func refresh(query: String) async
    func refreshDetail(of club: AssociationClub) async
    func createGroup(_ club: AssociationClub) async throws -> AssociationClub
    func updateGroup(_ club: AssociationClub) async throws -> AssociationClub
    func sendApplication(to club: AssociationClub, as applicant: GroupApplicant) async throws -> GroupApplication
    func answerApplication(_ application: GroupApplication, accept: Bool) async throws
    /// Records a company's membership where the group lives; the game books dues and rules itself.
    func enterGroup(_ club: AssociationClub, companyKey: String, trade: String, city: String, region: String) async throws
    func exitGroup(companyKey: String) async throws
}

/// The device groups need no server round trip, so each call answers at once.
extension AssociationService {
    var isLive: Bool { false }
    var status: AssociationStatus { .ready }
    func detailStatus(of club: AssociationClub) -> AssociationStatus { .ready }
    func memberCount(of club: AssociationClub) -> Int { members(of: club).count }
    func refresh(query: String) async {}
    func refreshDetail(of club: AssociationClub) async {}
    func createGroup(_ club: AssociationClub) async throws -> AssociationClub { save(club); return club }
    func updateGroup(_ club: AssociationClub) async throws -> AssociationClub { save(club); return club }
    func sendApplication(to club: AssociationClub, as applicant: GroupApplicant) async throws -> GroupApplication { apply(to: club, as: applicant) }
    func answerApplication(_ application: GroupApplication, accept: Bool) async throws { decide(application, accept: accept) }
    func enterGroup(_ club: AssociationClub, companyKey: String, trade: String, city: String, region: String) async throws {}
    func exitGroup(companyKey: String) async throws {}
}

final class AssociationStore: ObservableObject {
    static let shared = AssociationStore(service: AssociationStore.serverService(OnlineBackend.shared) ?? MockAssociationService())
    var service: AssociationService
    /// Bumped on every change so open screens redraw.
    @Published private(set) var revision: Int = 0
    private var refreshedAt: Date = .distantPast

    init(service: AssociationService = MockAssociationService()) { self.service = service }

    func pooledMembers(of club: AssociationClub, includingYou: Bool) -> Int {
        service.memberCount(of: club) + (includingYou ? 1 : 0)
    }

    /// Groups of real players when the app talks to the server; nil offline, where the device groups stand in.
    static func serverService(_ backend: any OnlineService) -> AssociationService? {
        (backend as? SupabaseOnlineService).map { (server: SupabaseOnlineService) -> AssociationService in SupabaseAssociationService(online: server) }
    }

    /// Switches to the server's groups if the session turned out to be online after the store was made.
    @MainActor func attachBackend(_ backend: any OnlineService) {
        guard !service.isLive, let live = Self.serverService(backend) else { return }
        service = live
        changed()
    }

    @MainActor func refresh(query: String = "") async {
        await service.refresh(query: query)
        changed()
    }

    @MainActor func refreshDetail(of club: AssociationClub) async {
        await service.refreshDetail(of: club)
        changed()
    }

    func isLeader(_ club: AssociationClub) -> Bool { club.ownerID != nil && club.ownerID == service.meID }

    func changed() { revision += 1 }

    /// The game's founding groups (for the player's trades and across trades) followed by the groups players made.
    func everyGroup(_ e: GameEngine) -> [AssociationClub] {
        var out: [AssociationClub] = []
        var seen: Set<String> = []
        func add(_ c: AssociationClub) { if seen.insert(c.id).inserted { out.append(c) } }
        for co in e.state.companies where co.status.isLive { add(AssociationCatalogue.tradeClub(tradeName: e.tradeName(co), region: co.countryCode)) }
        AssociationCatalogue.crossTrade.forEach(add)
        service.groups().forEach(add)
        return out
    }

    /// Groups this player leads or whose membership any of their companies hold.
    func myGroups(_ e: GameEngine) -> [AssociationClub] {
        var out: [AssociationClub] = service.groups().filter { isLeader($0) }
        for co in e.state.companies where co.status.isLive {
            guard let m = TradeAssociations.membership(e.state, companyID: co.id), !out.contains(where: { $0.id == m.club.id }) else { continue }
            out.append(m.club)
        }
        return out
    }

    func matches(_ c: AssociationClub, _ query: String) -> Bool {
        let q: String = query.trimmingCharacters(in: .whitespaces).lowercased()
        guard !q.isEmpty else { return true }
        return [c.name, c.tradeName ?? "", c.ownerName ?? "", c.region ?? ""].contains { $0.lowercased().contains(q) }
    }
}

extension AssociationStore {
    @MainActor func syncMembers(_ store: GameStore) {
        guard let e = store.engine else { return }
        attachBackend(OnlineBackend.shared)
        // Member counts come from the server, so a company that belongs to a group reads them again every few minutes.
        let belongs: Bool = e.state.companies.contains { (co: Company) -> Bool in co.status.isLive && TradeAssociations.membership(e.state, companyID: co.id) != nil }
        if service.isLive, belongs, Date().timeIntervalSince(refreshedAt) > 300 {
            refreshedAt = Date()
            Task { @MainActor in await refresh() }
        }
        for co in e.state.companies where co.status.isLive {
            guard let m = TradeAssociations.membership(e.state, companyID: co.id) else { continue }
            let n: Int = pooledMembers(of: m.club, includingYou: true)
            guard n != m.members else { continue }
            let id: Int = co.id
            _ = store.act { (g: inout GameEngine) in g.update { s, _, _ in TradeAssociations.setMembers(&s, companyID: id, members: n) } }
        }
    }
}
