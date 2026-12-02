import Foundation
import Businesses

final class MockAssociationService: AssociationService {
    let meID: String = "me"
    private static let key = "ledger.playerGroups.v1"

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

    func groups() -> [AssociationClub] { saved.created }

    func save(_ club: AssociationClub) {
        if let i = saved.created.firstIndex(where: { $0.id == club.id }) { saved.created[i] = club } else { saved.created.append(club) }
        persist()
    }

    func members(of club: AssociationClub) -> [AssociationMemberRow] { [] }

    func applications(for club: AssociationClub) -> [GroupApplication] {
        guard club.ownerID == meID, club.needsApproval == true else { return [] }
        return saved.applications.filter { $0.clubID == club.id && $0.applicantID != meID && $0.status == .pending }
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
        return saved.applications[i]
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
