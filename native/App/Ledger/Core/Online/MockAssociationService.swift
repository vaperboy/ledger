import Foundation
import Businesses

/// Player groups kept on this device: a few led by sample players, plus the ones this player creates. Applications to a sample
/// group are answered a few seconds later, the same way for the same player and group.
final class MockAssociationService: AssociationService {
    let meID: String = "me"
    private static let key = "ledger.playerGroups.v1"
    private static let answerDelay: Double = 8

    private struct Saved: Codable {
        var created: [AssociationClub] = []
        var applications: [GroupApplication] = []
        var decided: [String: GroupApplicationStatus] = [:]
        var joined: [String: [String]] = [:]
    }

    private var saved: Saved = Saved()
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if let data = defaults.data(forKey: Self.key), let s = try? JSONDecoder().decode(Saved.self, from: data) { saved = s }
    }

    private func persist() {
        if let data = try? JSONEncoder().encode(saved) { defaults.set(data, forKey: Self.key) }
    }

    private func roster() -> [PlayerProfile] { SampleRoster.players() }

    private func directory() -> [PlayerProfile] {
        OnlineDirectoryCache.players.isEmpty ? roster() : OnlineDirectoryCache.players
    }

    private func seeds() -> [AssociationClub] {
        let people: [PlayerProfile] = roster()
        guard !people.isEmpty else { return [] }
        func lead(_ i: Int) -> PlayerProfile { people[i % people.count] }
        let a: PlayerProfile = lead(0), b: PlayerProfile = lead(3), c: PlayerProfile = lead(6)
        let aCompany: OnlineCompany? = a.companies?.first
        let list: [AssociationClub?] = [
            GroupRules.create(id: "pg.seed.1", ownerID: a.id, ownerName: a.displayName, name: (aCompany?.trade ?? "Local") + " Owners", tradeName: aCompany?.trade,
                              region: a.countryCode, dues: 20, standards: [.staffPaid], minLevel: 0, needsApproval: false,
                              commitment: "Share what you learn about suppliers and prices."),
            GroupRules.create(id: "pg.seed.2", ownerID: b.id, ownerName: b.displayName, name: "Rising Owners", tradeName: nil, region: nil, dues: 0,
                              standards: [.outOfTheRed], minLevel: 5, needsApproval: true, commitment: "Check in once a month and help newer players."),
            GroupRules.create(id: "pg.seed.3", ownerID: c.id, ownerName: c.displayName, name: "Careful Payers", tradeName: nil, region: nil, dues: 35,
                              standards: [.staffPaid, .taxCurrent, .goodName], minLevel: 10, needsApproval: true, commitment: "Pay staff and tax on time, always."),
        ]
        return list.compactMap { $0 }
    }

    func groups() -> [AssociationClub] { seeds() + saved.created }

    func save(_ club: AssociationClub) {
        if let i = saved.created.firstIndex(where: { $0.id == club.id }) { saved.created[i] = club } else { saved.created.append(club) }
        persist()
    }

    func members(of club: AssociationClub) -> [AssociationMemberRow] {
        let seen: [String: PlayerProfile] = Dictionary(uniqueKeysWithValues: directory().map { ($0.id, $0) })
        var rows: [AssociationMemberRow] = []
        var added: Set<String> = []
        func add(_ raw: PlayerProfile, line: String?) {
            guard raw.id != meID, let shown = seen[raw.id], shown.relation != .blocked, added.insert(raw.id).inserted else { return }
            rows.append(AssociationMemberRow(id: raw.id, profile: shown, line: shown.relation == .friend ? line : nil))
        }
        let people: [PlayerProfile] = roster().filter { $0.privacy != .onlyMe }
        let leader: PlayerProfile? = club.ownerID.flatMap { id in people.first { $0.id == id } }
        let accepted: Set<String> = Set(saved.joined[club.id] ?? [])
        for raw in people {
            var s = SampleRoster.Stream(club.id + ":" + raw.id)
            if raw.id == leader?.id || accepted.contains(raw.id) { add(raw, line: raw.companies?.first.map { "\($0.trade) in \($0.city)" }); continue }
            if club.ownerID != nil { continue }
            if let trade = club.tradeName {
                guard raw.countryCode == club.region, let co = raw.companies?.first(where: { $0.trade.lowercased() == trade.lowercased() }) else { continue }
                add(raw, line: "\(co.trade) in \(co.city)")
            } else if s.next(100) < 45 {
                add(raw, line: nil)
            }
        }
        let leaderFirst: (AssociationMemberRow) -> Int = { (r: AssociationMemberRow) -> Int in r.id == leader?.id ? 1 : 0 }
        return rows.sorted { (x: AssociationMemberRow, y: AssociationMemberRow) -> Bool in
            leaderFirst(x) != leaderFirst(y) ? leaderFirst(x) > leaderFirst(y) : (x.profile.level ?? 0) > (y.profile.level ?? 0)
        }
    }

    func applications(for club: AssociationClub) -> [GroupApplication] {
        guard club.ownerID == meID, club.needsApproval == true else { return [] }
        var out: [GroupApplication] = saved.applications.filter { $0.clubID == club.id && $0.applicantID != meID && $0.status == .pending }
        for raw in roster() where raw.privacy != .onlyMe {
            let id: String = "in.\(club.id).\(raw.id)"
            guard saved.decided[id] == nil, !saved.applications.contains(where: { $0.id == id }) else { continue }
            var s = SampleRoster.Stream("apply:" + id)
            guard s.next(100) < 25, out.count < 4 else { continue }
            let co: OnlineCompany? = raw.companies?.first
            out.append(GroupApplication(id: id, clubID: club.id, applicantID: raw.id, applicantName: raw.displayName, level: raw.level, countryCode: raw.countryCode,
                                        companyKey: co?.id ?? raw.id, companyName: co?.name ?? "", note: "", status: .pending, sentAt: 0))
        }
        return out
    }

    func decide(_ application: GroupApplication, accept: Bool) {
        saved.decided[application.id] = accept ? .accepted : .declined
        saved.applications.removeAll { $0.id == application.id }
        if accept {
            var list: [String] = saved.joined[application.clubID] ?? []
            if !list.contains(application.applicantID) { list.append(application.applicantID) }
            saved.joined[application.clubID] = list
        }
        persist()
    }

    func myApplication(to club: AssociationClub, companyKey: String) -> GroupApplication? {
        guard let i = saved.applications.firstIndex(where: { $0.clubID == club.id && $0.applicantID == meID && $0.companyKey == companyKey }) else { return nil }
        var app: GroupApplication = saved.applications[i]
        if app.status == .pending, club.ownerID != meID, Date().timeIntervalSince1970 - app.sentAt >= Self.answerDelay {
            var s = SampleRoster.Stream("answer:" + app.id)
            app.status = s.next(100) < 80 ? .accepted : .declined
            saved.applications[i] = app
            persist()
        }
        return app
    }

    func apply(to club: AssociationClub, as applicant: GroupApplicant) -> GroupApplication {
        saved.applications.removeAll { $0.clubID == club.id && $0.applicantID == meID && $0.companyKey == applicant.companyKey }
        let app = GroupApplication(id: "out.\(club.id).\(applicant.companyKey)", clubID: club.id, applicantID: meID, applicantName: applicant.name, level: applicant.level,
                                   countryCode: applicant.countryCode, companyKey: applicant.companyKey, companyName: applicant.companyName,
                                   note: String(applicant.note.prefix(200)), status: .pending, sentAt: Date().timeIntervalSince1970)
        saved.applications.append(app)
        persist()
        return app
    }
}
