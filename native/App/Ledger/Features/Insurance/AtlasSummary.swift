import Foundation
import GameCore
import Countries
import Businesses
import Simulation

struct AtlasCompany: Equatable, Identifiable, Sendable {
    let id: Int
    let name: String
    let policies: [InsurancePolicyRow]
    let others: [OtherCoverRow]
    let alarmsFitted: Bool
    let alarmsCost: Double
    var logoID = ""
    var tradeID = ""
    var hue = ""
    var badge = ""

    var covered: [InsurancePolicyRow] { policies.filter { $0.isOn } }
    var uncovered: [InsurancePolicyRow] { policies.filter { !$0.isOn } }
    var weekly: Double { covered.reduce(0) { $0 + $1.weeklyPremium } }
}

struct AtlasSummary: ScreenSummary {
    var companies: [AtlasCompany]
    var buildings: [BuildingCoverRow]
    var claims: [InsuranceClaim]
    var paidThisYear: Double
    var today: Int
    var currencyCode: String
    var dateText: String

    var isEmpty: Bool { companies.isEmpty && buildings.isEmpty && claims.isEmpty }
    var coveredCount: Int { companies.reduce(0) { $0 + $1.covered.count } }
    var openClaims: [InsuranceClaim] { claims.filter(\.isOpen).sorted { $0.due < $1.due } }
    var paidClaims: [InsuranceClaim] { claims.filter { !$0.isOpen }.sorted { ($0.paidDay ?? 0) > ($1.paidDay ?? 0) } }

    func company(picked: Int?) -> AtlasCompany? {
        if let found = companies.first(where: { $0.id == picked }) { return found }
        let waiting = openClaims.first { claim in companies.contains { $0.id == claim.companyID } }
        return companies.first { $0.id == waiting?.companyID } ?? companies.first
    }

    func openClaims(of companyID: Int?) -> [InsuranceClaim] {
        let known = Set(companies.map(\.id))
        return openClaims.filter { $0.companyID == companyID || !known.contains($0.companyID) }
    }

    static func dayText(_ day: Int) -> String {
        let d = GameCalendar.date(week: day / 7, dayOffset: day % 7)
        return "\(d.day) \(GameCalendar.monthNames[d.month])"
    }

    static func headline(_ name: String, covered: Int, of total: Int) -> String {
        if total > 0, covered >= total { return "\(name) is covered for all \(total) risks" }
        return "\(name) is covered for \(covered) of \(total) risks"
    }

    static func priceLine(weekly: String, covered: Int) -> String {
        let words = ["one cover", "two covers", "three", "four", "five", "six", "seven"]
        guard covered > 0 else { return "Nothing is covered yet" }
        if covered == 1 { return "\(weekly) a week for \(words[0])" }
        if covered == 2 { return "\(weekly) a week for both" }
        return "\(weekly) a week for all \(covered <= words.count ? words[covered - 1] : String(covered))"
    }

    static func uncoveredText(_ p: InsurancePolicyRow, _ currency: Currency?) -> String {
        let cheapest = p.options.map(\.weeklyPremium).min()
        return uncoveredPrice(cheapest, p.blurb, cheapest.flatMap { currency?.amount($0) })
    }

    static func uncoveredPrice(_ cheapest: Double?, _ blurb: String, _ text: String?) -> String {
        guard cheapest != nil, let text else { return "Not covered" }
        return "Not covered. From \(text) a week. \(blurb)"
    }

    static func renewalText(today: Int, day: Int) -> String {
        let days = max(0, day - today)
        if days == 0 { return "renews today" }
        if days < 14 { return "renews in \(days) \(days == 1 ? "day" : "days")" }
        return "renews in \(days / 7) weeks"
    }

    static func make(_ e: GameEngine) -> AtlasSummary {
        let live: [Company] = e.state.companies.filter { (c: Company) -> Bool in c.status.isLive }
        let companies: [AtlasCompany] = live.compactMap { (c: Company) -> AtlasCompany? in
            guard let o = e.coverageOverview(companyID: c.id) else { return nil }
            return AtlasCompany(id: c.id, name: c.name, policies: o.policies, others: e.coversNotApplying(companyID: c.id), alarmsFitted: o.alarmsFitted, alarmsCost: o.alarmsCost,
                                logoID: e.companyLogoID(companyID: c.id), tradeID: c.type,
                                hue: e.companyStyle(companyID: c.id).theme, badge: e.companyStyle(companyID: c.id).badge)
        }
        let cur: Currency = e.homeCurrency
        return AtlasSummary(companies: companies, buildings: e.insuredBuildings, claims: e.insuranceClaims(),
                            paidThisYear: e.claimsPaidThisYear(), today: e.today, currencyCode: cur.country.currencyCode,
                            dateText: BrandMoney.dateText(week: e.state.week, day: e.state.day))
    }
}
