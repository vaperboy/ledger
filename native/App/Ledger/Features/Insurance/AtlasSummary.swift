import Foundation
import GameCore
import Countries
import Businesses
import Simulation

struct AtlasPolicy: Equatable, Identifiable, Sendable {
    let id: String
    let product: String
    let companyID: Int
    let companyName: String
    let name: String
    let blurb: String
    let isOn: Bool
    let yearly: Double
    let weekly: Double
    let insured: Double
    let sinceDay: Int?
    let renewalDay: Int?
    let number: String
    let art: ArtSource?

    var monthly: Double { yearly / 12 }
}

struct AtlasCompany: Equatable, Identifiable, Sendable {
    let id: Int
    let name: String
    let insurerName: String?
    let hasOverview: Bool
}

struct AtlasSummary: ScreenSummary {
    var companies: [AtlasCompany]
    var policies: [AtlasPolicy]
    var buildings: [BuildingCoverRow]
    var claims: [InsuranceClaim]
    var paidThisYear: Double
    var today: Int
    var activeCount: Int
    var count: Int
    var deductible: Double
    var currencyCode: String
    var dateText: String
    var hasOverview: Bool

    var covered: [AtlasPolicy] { policies.filter { $0.isOn } }
    var uncovered: [AtlasPolicy] { policies.filter { !$0.isOn } }
    var monthlyTotal: Double { covered.reduce(0) { $0 + $1.monthly } + buildings.reduce(0) { $0 + $1.weeklyPremium * 52 / 12 } }
    var insuredTotal: Double { covered.reduce(0) { $0 + $1.insured } + buildings.reduce(0) { $0 + $1.insuredAmount } }
    var nextRenewal: Int? { covered.compactMap(\.renewalDay).min() }
    var openClaims: [InsuranceClaim] { claims.filter(\.isOpen).sorted { $0.due < $1.due } }
    var paidClaims: [InsuranceClaim] { claims.filter { !$0.isOpen }.sorted { ($0.paidDay ?? 0) > ($1.paidDay ?? 0) } }

    static func dayText(_ day: Int) -> String {
        let d = GameCalendar.date(week: day / 7, dayOffset: day % 7)
        return "\(d.day) \(GameCalendar.monthNames[d.month])"
    }

    static func make(_ e: GameEngine) -> AtlasSummary {
        let live: [Company] = e.state.companies.filter { (c: Company) -> Bool in c.status.isLive }
        var companies: [AtlasCompany] = []
        var policies: [AtlasPolicy] = []
        for c in live {
            let o: CoverageOverview? = e.coverageOverview(companyID: c.id)
            companies.append(AtlasCompany(id: c.id, name: c.name, insurerName: o?.insurer?.name, hasOverview: o != nil))
            for p in o?.policies ?? [] {
                policies.append(AtlasPolicy(id: "\(c.id).\(p.id)", product: p.id, companyID: c.id, companyName: c.name, name: p.name, blurb: p.blurb, isOn: p.isOn,
                                            yearly: p.weeklyPremium * 52, weekly: p.weeklyPremium, insured: p.insuredAmount,
                                            sinceDay: p.sinceDay, renewalDay: p.renewalDay, number: p.number,
                                            art: ArtLibrary.cellSource(.items, ArtLibrary.itemKey(group: "insurance", familyKey: p.id, seed: p.id) ?? "")))
            }
        }
        let cur: Currency = e.homeCurrency
        return AtlasSummary(companies: companies, policies: policies, buildings: e.insuredBuildings, claims: e.insuranceClaims(),
                            paidThisYear: e.claimsPaidThisYear(), today: e.today,
                            activeCount: policies.filter { $0.isOn }.count, count: policies.count,
                            deductible: cur.scaledPrice(10000), currencyCode: cur.country.currencyCode,
                            dateText: BrandMoney.dateText(week: e.state.week, day: e.state.day),
                            hasOverview: companies.contains { (c: AtlasCompany) -> Bool in c.hasOverview })
    }
}
