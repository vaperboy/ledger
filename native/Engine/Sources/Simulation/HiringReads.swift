import Foundation
import GameCore
import Countries
import Businesses

public struct HiringSearchOption: Identifiable, Equatable, Sendable {
    public var id: String { title }
    public var mode: Hiring.SearchMode
    public var title: String
    public var fee: Double
    public var applicantsMin: Int
    public var applicantsMax: Int
    public var note: String
}

public struct Applicant: Identifiable, Equatable, Sendable {
    public var id: Int { personID }
    public var personID: Int
    public var name: String
    public var age: Int
    public var role: String
    public var cvImpression: String
    public var claimedExperienceYears: Double?
    public var resume: String
    public var marketMonthly: Double
    public var seems: String
    public var referencesChecked: Bool
    public var trialObservations: [String]
    public var faceKey: String? = nil
    public var marketYearly: Double { marketMonthly * 12 }
}

public extension GameEngine {
    var replacementGuaranteeWeeks: Int { data.balance.replacementGuaranteeWeeks }

    func freeReplacements(companyID: Int, role: String) -> Int { state.company(companyID).map { Hiring.freeReplacements($0, role: role) } ?? 0 }

    func hiringSearchOptions() -> [HiringSearchOption] {
        func option(_ m: Hiring.SearchMode, _ title: String, _ note: String) -> HiringSearchOption {
            let n = Hiring.applicantsFound(m)
            return HiringSearchOption(mode: m, title: title, fee: Hiring.searchFee(m), applicantsMin: n.lowerBound, applicantsMax: n.upperBound, note: note)
        }
        return [option(.ads, "Job ad", "Ads reach many people over a few weeks, but skills vary."),
                option(.agency, "Agency", "Costs much more and keeps a share of the pay for two years: suggestions now, better fits later.")]
    }

    func applicant(personID: Int, companyID: Int) -> Applicant? {
        guard let p = state.people[personID], p.employerID == 0 else { return nil }
        let market = marketWage(role: p.role, companyID: companyID)
        let exp = claimedExperienceYears(personID: personID)
        return Applicant(personID: p.id, name: p.name, age: p.age, role: p.role, cvImpression: Self.cvImpression(claimed: p.claimedSkill, experience: exp), claimedExperienceYears: exp,
                         resume: p.str("resume"), marketMonthly: market, seems: Self.firstImpression(experience: exp),
                         referencesChecked: p.flag("checked"), trialObservations: p.value("trialObs").array.map { $0.string }, faceKey: p.faceKey)
    }

    private static func firstImpression(experience: Double?) -> String {
        if (experience ?? 0) <= 1 { return "Eager" }
        if (experience ?? 0) >= 12 { return "Seasoned" }
        return "Steady"
    }

    static func cvImpression(claimed: Double, experience: Double?) -> String {
        let level = claimed >= 70 ? "Says: very good" : claimed >= 50 ? "Says: good" : claimed >= 30 ? "Says: still learning" : "Says: a beginner"
        guard let e = experience, e > 0 else { return level }
        return level + " \u{00B7} \(String(format: "%g", e)) \(e == 1 ? "year" : "years")"
    }

    func hireYesChance(post: HirePost, companyID: Int?, personID: Int, monthlyWage: Double, terms: Hiring.Terms = Hiring.Terms()) -> Double? {
        guard let n = state.people[personID], n.employerID == 0, let ctx = postContext(post, companyID: companyID) else { return nil }
        if hireTermsProblem(post: post, companyID: companyID, personID: personID, terms: terms) != nil { return 0 }
        let wage = ctx.company.map { max(monthlyWage, World(state: state, data: data).minimumWage($0)) } ?? monthlyWage
        let talk = Negotiation.State.resume(n, party: ctx.employer, week: state.week)
        if talk.counter > 0 && wage >= talk.counter { return 1 }
        let opening = Hiring.position(for: n, factor: hireTalkFactor(post, person: n, terms: terms, ctx: ctx)).opening
        let range = Hiring.temperament(of: n).reservation
        guard opening > 0 else { return 1 }
        let floor = max(range.lowerBound, talk.lastOffer / opening)
        let share = wage / opening
        if share >= range.upperBound { return 1 }
        guard share > floor, range.upperBound > floor else { return 0 }
        return (share - floor) / (range.upperBound - floor)
    }
}
