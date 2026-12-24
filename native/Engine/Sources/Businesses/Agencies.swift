import Foundation
import GameCore
import Countries
import Finance

public enum Agencies {
    public enum Goal: String, CaseIterable, Sendable {
        case newCustomers, regulars, quietDays, launch
        public var words: String {
            switch self {
            case .newCustomers: return "new customers"
            case .regulars: return "more regulars"
            case .quietDays: return "a full shop on quiet days"
            case .launch: return "to launch something new"
            }
        }
        var channels: [String: Double] {
            switch self {
            case .newCustomers: return ["meta": 1.3, "google": 1.3, "tiktok": 1.2, "bill": 1.1, "flyer": 1.1]
            case .regulars: return ["mail": 2.2, "ref": 1.8]
            case .quietDays: return ["flyer": 1.6, "local": 1.4, "mail": 1.3, "google": 1.1]
            case .launch: return ["tiktok": 1.5, "meta": 1.3, "bill": 1.3, "fair": 1.2, "primetime": 1.1]
            }
        }
        var headlines: [String] {
            switch self {
            case .newCustomers: return ["Come and see.", "New in your street.", "Try us once."]
            case .regulars: return ["Your usual is waiting.", "Good to see you again.", "Bring a friend."]
            case .quietDays: return ["Quiet today. Come in.", "No queue now.", "Midweek is yours."]
            case .launch: return ["Just in.", "Something new.", "First taste."]
            }
        }
    }

    public enum Crowd: String, CaseIterable, Sendable {
        case offices, students, families, everyone
        public var words: String {
            switch self {
            case .offices: return "office people"
            case .students: return "students"
            case .families: return "families"
            case .everyone: return "everyone nearby"
            }
        }
        var channels: [String: Double] {
            switch self {
            case .offices: return ["b2b": 1.6, "google": 1.4, "fair": 1.2, "seo": 1.1]
            case .students: return ["tiktok": 1.6, "meta": 1.3, "flyer": 1.2]
            case .families: return ["local": 1.5, "flyer": 1.3, "mail": 1.2]
            case .everyone: return ["bill": 1.3, "local": 1.2, "meta": 1.1]
            }
        }
    }

    public enum Nerve: String, CaseIterable, Sendable {
        case safe, mixed, risky
        public var hint: String {
            switch self {
            case .safe: return "Safe. Little can go wrong."
            case .mixed: return "Could go either way."
            case .risky: return "Risky. Could fly, could fall flat."
            }
        }
        var odds: ClosedRange<Double> {
            switch self {
            case .safe: return 0.9...1.2
            case .mixed: return 0.7...1.5
            case .risky: return 0.35...2.2
            }
        }
        var weeks: Int { self == .safe ? 4 : self == .mixed ? 3 : 2 }
        var share: Double { self == .safe ? 0.65 : self == .mixed ? 0.85 : 1 }
    }

    public struct Brief: Equatable, Hashable, Sendable {
        public var goal: Goal
        public var crowd: Crowd
        public var budget: Double
        public init(goal: Goal, crowd: Crowd, budget: Double) { self.goal = goal; self.crowd = crowd; self.budget = budget }
    }

    public struct Offer: Equatable, Sendable, Identifiable {
        public var id: Int
        public var agency: String
        public var person: String
        public var ownCompanyID: Int?
        public var nerve: Nerve
        public var headline: String
        public var colour: Int
        public var weeks: Int
        public var price: Double
        public var channels: [String: Double]
    }

    public struct Week: Equatable, Sendable {
        public var week: Int
        public var newCustomers: Double
        public var earned: Double
        public var cost: Double
    }

    public struct Campaign: Equatable, Sendable {
        public var agency: String
        public var person: String
        public var ownCompanyID: Int?
        public var goal: Goal
        public var crowd: Crowd
        public var nerve: Nerve
        public var headline: String
        public var colour: Int
        public var start: Int
        public var end: Int
        public var price: Double
        public var channels: [String]
        public var factor: Double
        public var done: Bool
        public var spent: Double
        public var ratio: Double
        public var carried: Double
        public var weeks: [Week]

        public var newCustomers: Double { weeks.reduce(0) { $0 + $1.newCustomers } }
        public var earned: Double { weeks.reduce(0) { $0 + $1.earned } }
        public var net: Double { earned - spent }
        public func interest(week: Int) -> Double { Agencies.interest(age: week - start) }

        public func reason(week: Int) -> String {
            if factor < 0.8 { return "The idea did not land with people." }
            if interest(week: week) < 0.75 { return "People have seen it too often." }
            if !weeks.isEmpty && newCustomers < 1 { return "Too few new people noticed, or there was no room to serve them." }
            if factor > 1.3 { return "It took off: people talked about it." }
            return "It did what the agency said it would."
        }

        public init?(json j: JSONValue) {
            guard !j.isNull, let goal = Goal(rawValue: j["goal"].string), let crowd = Crowd(rawValue: j["crowd"].string),
                  let nerve = Nerve(rawValue: j["nerve"].string) else { return nil }
            agency = j["agency"].string
            person = j["person"].string
            ownCompanyID = j["own"].isNull ? nil : j["own"].int
            self.goal = goal
            self.crowd = crowd
            self.nerve = nerve
            headline = j["head"].string
            colour = j["colour"].int
            start = j["start"].int
            end = j["end"].int
            price = j["price"].double
            channels = j["ch"].array.map { $0.string }
            factor = j["f"].double
            done = j["done"].bool
            spent = j["spent"].double
            ratio = max(1, j["ratio"].double)
            carried = j["acc"].double
            weeks = j["weeks"].array.map { Week(week: $0["w"].int, newCustomers: $0["n"].double, earned: $0["e"].double, cost: $0["c"].double) }
        }

        init(offer: Offer, brief: Brief, week: Int, factor: Double) {
            agency = offer.agency
            person = offer.person
            ownCompanyID = offer.ownCompanyID
            goal = brief.goal
            crowd = brief.crowd
            nerve = offer.nerve
            headline = offer.headline
            colour = offer.colour
            start = week
            end = week + offer.weeks
            price = offer.price
            channels = offer.channels.keys.sorted()
            self.factor = factor
            done = false
            spent = 0
            ratio = 1
            carried = 0
            weeks = []
        }

        var json: JSONValue {
            var o: [String: JSONValue] = [
                "agency": .string(agency), "person": .string(person), "goal": .string(goal.rawValue), "crowd": .string(crowd.rawValue),
                "nerve": .string(nerve.rawValue), "head": .string(headline), "colour": .number(Double(colour)), "start": .number(Double(start)),
                "end": .number(Double(end)), "price": .number(price), "ch": .array(channels.map { .string($0) }), "f": .number(factor),
                "done": .bool(done), "spent": .number(spent), "ratio": .number(ratio), "acc": .number(carried),
                "weeks": .array(weeks.map { .object(["w": .number(Double($0.week)), "n": .number($0.newCustomers), "e": .number($0.earned), "c": .number($0.cost)]) }),
            ]
            if let own = ownCompanyID { o["own"] = .number(Double(own)) }
            return .object(o)
        }
    }

    static let keptWeeks = 12
    static let freshWeeks = 3
    static let tiringPerWeek = 0.14
    static let floorInterest = 0.3

    public static func interest(age: Int) -> Double { max(floorInterest, 1 - tiringPerWeek * Double(max(0, age - freshWeeks))) }

    public static func campaign(_ co: Company) -> Campaign? { Campaign(json: co.value(CompanyKey.agencyCampaign)) }

    static func keep(_ campaign: Campaign, in co: inout Company) { co.set(CompanyKey.agencyCampaign, campaign.json) }

    public static func offeredChannels(_ co: Company, _ w: World, tables: MarketingTables) -> [MarketingChannel] {
        let country = w.country(co)
        return tables.channels.values.compactMap { $0.offered(in: country) }
            .filter { $0.onlyInCountry == nil || $0.onlyInCountry == co.countryCode }
            .filter { FranchiseStandards.campaignRefusal(co, channel: $0.id) == nil }
            .sorted { $0.id < $1.id }
    }

    static func weekRevenue(_ co: Company, _ bd: Trade) -> Double {
        max(co.lastWeekRevenue, (co.activityHistory.last?.revenue ?? 0) / 4.33)
    }

    public static func budgets(_ s: GameState, companyID: Int, data: GameData) -> [Double] {
        guard let co = s.company(companyID), let bd = data.catalog[co.type] else { return [] }
        let cur = World(state: s, data: data).currency(co)
        let base = max(weekRevenue(co, bd), bd.normalDemand * bd.ticket * cur.country.costIndex * 0.5)
        return [0.4, 1.0, 2.5].map { cur.tidy(max(cur.scaledPrice(500), base * $0)) }
    }

    static func score(_ c: MarketingChannel, _ brief: Brief, _ bd: Trade, _ co: Company, _ w: World, weekly: Double, tables: MarketingTables) -> Double {
        let reach = c.efficiency * (1 - exp(-weekly / max(1, c.scale(in: w.currency(co)))))
        var v = reach * Marketing.channelAffinity(bd, c.id, tables.affinityByFamily, tables.affinityByTrade)
        v *= brief.goal.channels[c.id] ?? 0.8
        v *= brief.crowd.channels[c.id] ?? 0.9
        if c.isNational { v *= Marketing.nationalFit(co, w) }
        return v
    }

    public static func offers(_ s: GameState, companyID: Int, brief: Brief, data: GameData, tables: MarketingTables) -> [Offer] {
        guard let co = s.company(companyID), let bd = data.catalog[co.type], brief.budget > 0 else { return [] }
        let w = World(state: s, data: data)
        let channels = offeredChannels(co, w, tables: tables)
        guard !channels.isEmpty else { return [] }
        let own = s.companies.first { $0.type == "mktg" && $0.status == .open && $0.id != co.id }
        let country = w.country(co)
        var used: Set<String> = []
        return Nerve.allCases.enumerated().map { (i: Int, nerve: Nerve) -> Offer in
            let seed = "agency:\(s.seed):\(s.week):\(companyID):\(brief.goal.rawValue):\(brief.crowd.rawValue):\(i)"
            var roll = HashedRandom(seed)
            let price = jsRound(brief.budget * nerve.share)
            let weekly = price / Double(nerve.weeks)
            let fitting = channels.filter { c in
                c.minimumWeeks <= max(nerve.weeks, 4) && (nerve != .safe || !c.isHighVariance) && weekly >= c.scale(in: w.currency(co)) * 0.05
            }
            let pool = fitting.isEmpty ? channels.filter { !$0.isPrimeTime } : fitting
            let ranked = pool.map { c -> (MarketingChannel, Double) in
                var v = score(c, brief, bd, co, w, weekly: weekly, tables: tables)
                if nerve == .risky && c.isHighVariance { v *= 1.6 }
                if used.contains(c.id) { v *= 0.6 }
                return (c, v)
            }.sorted { ($0.1, $1.0.id) > ($1.1, $0.0.id) }
            let picks = Array(ranked.prefix(nerve == .risky ? 1 : 2))
            used.formUnion(picks.map { $0.0.id })
            let total = picks.reduce(0) { $0 + $1.1 }
            var split: [String: Double] = [:]
            for (c, v) in picks { split[c.id] = jsRound(weekly * (total > 0 ? v / total : 1 / Double(picks.count))) }
            let person = Personas.person(seed, country: country, trade: "mktg")
            let mine = i == 0 ? own : nil
            let lines = brief.goal.headlines
            return Offer(id: i, agency: mine?.name ?? person.company, person: mine == nil ? person.name : "Your agency", ownCompanyID: mine?.id,
                         nerve: nerve, headline: lines[Int(roll.next() * Double(lines.count)) % lines.count], colour: Int(roll.next() * 6) % 6,
                         weeks: nerve.weeks, price: split.values.reduce(0, +) * Double(nerve.weeks), channels: split)
        }
    }

    public static func running(_ co: Company) -> [(channel: String, weekly: Double)] {
        co.value(CompanyKey.marketing).object.sorted { $0.key < $1.key }.compactMap { k, v in v["b"].double > 0 ? (k, v["b"].double) : nil }
    }

    public static func launch(_ s: inout GameState, companyID: Int, brief: Brief, offer: Offer) -> String? {
        guard let i = s.companyIndex(companyID) else { return "That company no longer exists." }
        var co = s.companies[i]
        guard running(co).isEmpty else { return "Stop what is running now first." }
        guard !offer.channels.isEmpty else { return "This agency has nothing to offer here." }
        let factor = s.random.range(offer.nerve.odds.lowerBound, offer.nerve.odds.upperBound)
        var mkt = co.value(CompanyKey.marketing)
        var mktEnd = co.value("mktEnd")
        for (k, b) in offer.channels {
            mkt[k] = .object(["b": .number(b), "since": .number(Double(s.week)), "lock": .number(Double(s.week))])
            mktEnd = Marketing.removing(mktEnd, k)
        }
        co.set(CompanyKey.marketing, mkt)
        co.set("mktEnd", mktEnd)
        keep(Campaign(offer: offer, brief: brief, week: s.week, factor: factor), in: &co)
        s.companies[i] = co
        return nil
    }

    static func close(_ campaign: inout Campaign, in co: inout Company) {
        var mkt = co.value(CompanyKey.marketing)
        for k in campaign.channels { mkt = Marketing.removing(mkt, k) }
        co.set(CompanyKey.marketing, mkt)
        campaign.done = true
        keep(campaign, in: &co)
    }

    public static func stop(_ s: inout GameState, companyID: Int) {
        guard let i = s.companyIndex(companyID), var c = campaign(s.companies[i]), !c.done else { return }
        close(&c, in: &s.companies[i])
    }

    public static func extend(_ s: inout GameState, companyID: Int) -> Bool {
        guard let i = s.companyIndex(companyID), var c = campaign(s.companies[i]), !c.done else { return false }
        c.end += 1
        c.price += c.channels.reduce(0) { $0 + s.companies[i].value(CompanyKey.marketing)[$1]["b"].double }
        keep(c, in: &s.companies[i])
        return true
    }

    static func begin(_ s: inout GameState, companyIndex i: Int) -> Campaign? {
        guard var c = campaign(s.companies[i]), !c.done else { return nil }
        let mkt = s.companies[i].value(CompanyKey.marketing)
        c.channels = c.channels.filter { !mkt[$0].isNull }
        if c.channels.isEmpty {
            c.done = true
            keep(c, in: &s.companies[i])
            return nil
        }
        if s.week >= c.end {
            s.note("\(s.companies[i].name): the campaign by \(c.agency) has ended.", tone: "n", companyID: s.companies[i].id)
            close(&c, in: &s.companies[i])
            return nil
        }
        return c
    }

    static func report(_ c: inout Campaign, _ co: Company, week: Int, cost: Double) {
        let last = co.lastWeek
        var extra = 0.0, earned = 0.0
        if c.ratio > 1 && last.units > 0 {
            extra = max(0, last.units - min(last.units, max(last.demand, last.units) / c.ratio))
            let margin = last.revenue > 0 ? clamp(1 - last.cogs / last.revenue, 0, 1) : 0
            earned = extra * (last.revenue / last.units) * margin
        }
        c.spent += cost
        c.weeks.append(Week(week: week, newCustomers: extra, earned: earned, cost: cost))
        if c.weeks.count > keptWeeks {
            let dropped = c.weeks.removeFirst()
            c.weeks[0].newCustomers += dropped.newCustomers
            c.weeks[0].earned += dropped.earned
            c.weeks[0].cost += dropped.cost
        }
    }
}
