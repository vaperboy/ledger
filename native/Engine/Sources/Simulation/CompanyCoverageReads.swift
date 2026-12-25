import Foundation
import GameCore
import Countries
import Finance
import Businesses
import Events
import Property

public struct CoverOption: Equatable, Sendable, Identifiable {
    public var level: CoverLevel
    public var amount: Double
    public var weeklyPremium: Double
    public var id: Int { level.rawValue }
}

public struct InsurancePolicyRow: Equatable, Sendable, Identifiable {
    public var id: String
    public var name: String
    public var blurb: String
    public var isOn: Bool
    public var weeklyPremium: Double
    public var insuredAmount: Double
    public var sinceDay: Int?
    public var renewalDay: Int?
    public var number: String
    public var ownShare: Double
    public var level: CoverLevel
    public var options: [CoverOption]
    public var isBlocked: Bool
    public var isUnderInsured: Bool
}

public struct OtherCoverRow: Equatable, Sendable, Identifiable {
    public var id: String
    public var name: String
    public var blurb: String
    public var reason: String
}

public struct BuildingCoverRow: Equatable, Sendable, Identifiable {
    public var id: Int
    public var name: String
    public var insuredAmount: Double
    public var weeklyPremium: Double
}

public struct AdviserOption: Equatable, Sendable, Identifiable {
    public var id: Int
    public var kind: Advisers.Kind
    public var name: String
    public var rating: Double
    public var reviews: Int?
    public var monthlyFee: Double
    public var premiumFactor: Double?
    public var payoutReliability: Double?
    public var errorRate: Double?
    public var isCurrent: Bool
    public var ownFirmID: Int?
}

public struct CoverageOverview: Equatable, Sendable {
    public var insurer: AdviserOption?
    public var lawFirm: AdviserOption?
    public var policies: [InsurancePolicyRow]
    public var activeCount: Int { policies.filter { $0.isOn }.count }
    public var weeklyPremiums: Double { policies.filter { $0.isOn }.reduce(0) { $0 + $1.weeklyPremium } }
    public var lawMonthly: Double { lawFirm?.monthlyFee ?? 0 }
    public var alarmsFitted: Bool
    public var alarmsCost: Double
}

public extension GameEngine {
    mutating func prepareAdvisers(companyID: Int) {
        update { s, d, _ in
            guard let co = s.company(companyID) else { return }
            _ = Providers.pool(for: co.countryCode, state: &s, countries: d.countries)
        }
    }

    private func adviserOption(_ j: JSONValue, kind: Advisers.Kind, current: JSONValue) -> AdviserOption {
        let own = j["own"].isNull ? nil : j["own"].int
        let isCurrent = own != nil ? current["own"].int == own : (!current.isNull && current["own"].isNull && current["id"].int == j["id"].int)
        return AdviserOption(id: own ?? j["id"].int, kind: kind, name: j["name"].string, rating: j["rating"].double,
                             reviews: j["reviews"].isNull ? nil : j["reviews"].int, monthlyFee: j["fee"].double,
                             premiumFactor: j["premM"].isNull ? nil : j["premM"].double, payoutReliability: j["payM"].isNull ? nil : j["payM"].double,
                             errorRate: j["err"].isNull ? nil : j["err"].double, isCurrent: isCurrent, ownFirmID: own)
    }

    func adviserChoices(companyID: Int, kind: Advisers.Kind) -> [AdviserOption] {
        guard let co = state.company(companyID) else { return [] }
        let current = Advisers.current(co, kind)
        let own = Advisers.ownFirms(state, for: companyID, kind: kind).map { adviserOption(Advisers.ownProvider(state, kind: kind, firm: $0, data: data), kind: kind, current: current) }
        return own + adviserOffers(companyID: companyID, kind: kind).map { adviserOption($0, kind: kind, current: current) }
    }

    func coverageOverview(companyID: Int) -> CoverageOverview? {
        guard let co = state.company(companyID) else { return nil }
        let w = World(state: state, data: data)
        func current(_ kind: Advisers.Kind) -> AdviserOption? {
            let j = Advisers.current(co, kind)
            return j.isNull ? nil : adviserOption(j, kind: kind, current: j)
        }
        return CoverageOverview(insurer: current(.insurer), lawFirm: current(.law), policies: CoverPricing.policies(co, w, data: data, marketing: marketing),
                                alarmsFitted: Cover.alarmsFitted(co), alarmsCost: Cover.fitAlarmsCost(co, w.currency(co)))
    }

    func coversNotApplying(companyID: Int) -> [OtherCoverRow] {
        guard let co = state.company(companyID) else { return [] }
        return CoverKind.allCases.filter { !Cover.offered($0, co, state, data: data) }.map {
            OtherCoverRow(id: $0.rawValue, name: marketing.coverName($0), blurb: marketing.coverBlurb($0), reason: CoverRisks.whyNot($0))
        }
    }

    func coverRisks(companyID: Int, kind: CoverKind) -> [String] {
        guard let co = state.company(companyID), Cover.offered(kind, co, state, data: data), let trade = data.catalog[co.type] else { return [] }
        var lines = CoverRisks.fixed(kind, co, state, data: data)
        var happening: [GameEvent] = trade.eventIDs.compactMap { events[$0] }.filter { $0.appliesTo(trade) }
        happening += EventPack.events.filter { EventPack.appliesTo($0, trade: trade, country: co.countryCode) }.map(\.event)
        for event in happening where CoverRisks.pays(kind, event) {
            let line = event.text.replacingOccurrences(of: "{n}", with: co.name)
            if !line.contains("{"), !lines.contains(line) { lines.append(line) }
        }
        return Array(lines.prefix(CoverRisks.shown))
    }

    var today: Int { Claims.today(state) }

    func insuranceClaims() -> [InsuranceClaim] { Claims.all(state) }

    func claimsPaidThisYear() -> Double { Claims.paidInYear(state) }

    var insuredBuildings: [BuildingCoverRow] {
        let rules = BuildRules(state: state, data: data)
        return state.buildingsOwned().filter(\.insured).map { b in
            let value = state.buildingValue(b.assetRef)
            return BuildingCoverRow(id: b.id, name: "The \(b.kind.rawValue) in \(b.plot.district)", insuredAmount: max(value, b.buildCost),
                                    weeklyPremium: PropertyInsurance.monthlyPremium(b, value: value, area: state.areaPremiumShare(b.assetRef), tuning: rules.property) * 12 / 52)
        }
    }

    mutating func settlePolicyDates() {
        let tables = marketing
        update { s, d, _ in CoverRenewal.run(&s, data: d, marketing: tables) }
    }
}

enum CoverRisks {
    static let shown = 4

    static func whyNot(_ kind: CoverKind) -> String {
        switch kind {
        case .fire: return "For businesses with property to damage, not finance firms."
        case .theft: return "For shops, venues, production and places with a shopfront."
        case .injury: return "Applies once the company has staff."
        case .vehicles: return "Applies once the company owns a vehicle."
        case .claims: return "Not for haulage, clubs or power companies."
        case .closed: return "For shops, venues and production that can be forced to close."
        case .cyber: return "For companies that trade online or hold sensitive records."
        }
    }

    static func fixed(_ kind: CoverKind, _ co: Company, _ s: GameState, data: GameData) -> [String] {
        switch kind {
        case .fire: return WeatherEvents.physical(s, co, data) ? ["A storm or flood damages \(co.name)."] : []
        case .injury: return ["Someone on the staff of \(co.name) is hurt at work."]
        case .vehicles: return ["A vehicle of \(co.name) is in an accident."]
        case .theft, .claims, .closed, .cyber: return []
        }
    }

    static func pays(_ kind: CoverKind, _ event: GameEvent) -> Bool {
        if kind == .claims, event.id == "g_lawsuit" { return true }
        return (event.options.map(\.effects) + [event.automaticEffects]).contains { fx in
            if kind == .closed, !fx["close"].isNull { return true }
            if kind == .fire, !fx["stock"].isNull { return true }
            let costs = !fx["loss"].isNull || !fx["gamble"]["ok"]["loss"].isNull || !fx["gamble"]["bad"]["loss"].isNull
            return costs && CoverKind.forEvent(event.id, category: event.category) == kind
        }
    }
}

enum CoverPricing {
    static func policies(_ co: Company, _ w: World, data: GameData, marketing: MarketingTables) -> [InsurancePolicyRow] {
        CoverKind.allCases.filter { Cover.offered($0, co, w.state, data: data) }.map { row(co, w, $0, marketing: marketing) }
    }

    private static func row(_ co: Company, _ w: World, _ kind: CoverKind, marketing: MarketingTables) -> InsurancePolicyRow {
        let isOn = Cover.isOn(co, kind)
        let record = Cover.record(co, kind)
        let rate = marketing.coverRate(kind)
        let factor = Cover.surcharge(co, week: w.state.week)
        let amount = Cover.insuredAmount(co, kind, w)
        let options = CoverLevel.allCases.map { level -> CoverOption in
            let covered = Cover.amount(co, kind, level: level, w)
            return CoverOption(level: level, amount: covered, weeklyPremium: jsRound(Cover.weeklyPrice(co, kind, amount: covered, rate: rate, w) * factor))
        }
        let since: Int? = isOn && !record["w"].isNull ? record["w"].int * 7 + record["d"].int : nil
        let renewal: Int? = isOn && !record["r"].isNull ? record["r"].int : nil
        return InsurancePolicyRow(id: kind.rawValue, name: marketing.coverName(kind), blurb: marketing.coverBlurb(kind), isOn: isOn,
                                  weeklyPremium: jsRound(Cover.price(co, kind, rate: rate, w) * factor), insuredAmount: amount, sinceDay: since, renewalDay: renewal,
                                  number: isOn ? record["no"].string : "", ownShare: Cover.ownShare(amount, w.currency(co)), level: Cover.level(co, kind), options: options,
                                  isBlocked: Cover.openMatter(w.state, companyID: co.id, kind),
                                  isUnderInsured: isOn && amount < Cover.fullValue(co, kind, w) * 0.9)
    }
}
