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
}

final class AssociationStore: ObservableObject {
    static let shared = AssociationStore()
    var service: AssociationService
    /// Bumped on every change so open screens redraw.
    @Published private(set) var revision: Int = 0

    init(service: AssociationService = MockAssociationService()) { self.service = service }

    func pooledMembers(of club: AssociationClub, includingYou: Bool) -> Int {
        service.members(of: club).count + (includingYou ? 1 : 0)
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
        for co in e.state.companies where co.status.isLive {
            guard let m = TradeAssociations.membership(e.state, companyID: co.id) else { continue }
            let n: Int = pooledMembers(of: m.club, includingYou: true)
            guard n != m.members else { continue }
            let id: Int = co.id
            _ = store.act { (g: inout GameEngine) in g.update { s, _, _ in TradeAssociations.setMembers(&s, companyID: id, members: n) } }
        }
    }
}
