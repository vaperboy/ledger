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
        public var weeks: Int { self == .safe ? 4 : self == .mixed ? 3 : 2 }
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
        public var quality: Double = 50
        public var orderID: String? = nil
        public var surcharge: Double = 0
    }

    public struct Listing: Equatable, Sendable {
        public var nerve: Nerve
        public var price: Double
        public var jobs: Int
        public init(nerve: Nerve, price: Double, jobs: Int) { self.nerve = nerve; self.price = price; self.jobs = jobs }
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
        public var orderID: String? = nil
        public var paidUntil: Int? = nil
        public var rating: Int? = nil

        public func prepaid(week: Int) -> Bool { paidUntil.map { week < $0 } ?? false }
        public var newCustomers: Double { weeks.reduce(0) { $0 + $1.newCustomers } }
        public var earned: Double { weeks.reduce(0) { $0 + $1.earned } }
        public var net: Double { earned - spent }
        public var length: Int { max(1, end - start) }
        public func weekNumber(week: Int) -> Int { min(max(1, week - start + 1), length) }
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
            orderID = j["order"].isNull ? nil : j["order"].string
            paidUntil = j["paid"].isNull ? nil : j["paid"].int
            rating = j["stars"].isNull ? nil : j["stars"].int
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
            ratio = 1
            carried = 0
            weeks = []
            spent = offer.surcharge
            orderID = offer.orderID
            paidUntil = offer.orderID == nil ? nil : week + offer.weeks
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
            if let orderID { o["order"] = .string(orderID) }
            if let paidUntil { o["paid"] = .number(Double(paidUntil)) }
            if let rating { o["stars"] = .number(Double(rating)) }
            return .object(o)
        }
    }

    public static let trade = "mktg"
    static let craftRoles: Set<String> = ["marketer", "designer"]
    public static let agencyShare = 0.85
    static let keptWeeks = 12
    static let freshWeeks = 3
    static let tiringPerWeek = 0.14
    static let floorInterest = 0.3

    public static func interest(age: Int) -> Double { max(floorInterest, 1 - tiringPerWeek * Double(max(0, age - freshWeeks))) }

    public static func agencies(_ s: GameState, except companyID: Int? = nil) -> [Company] {
        s.companies.filter { $0.type == trade && $0.status == .open && $0.id != companyID }
    }

    public static func quality(_ s: GameState, _ agency: Company) -> Double {
        let craft: [Double] = s.staff(of: agency).filter { craftRoles.contains($0.role) }.compactMap { m in
            s.people[m.id].map { clamp($0.skill + m.skillGain, 0, 100) }
        }
        let team = craft.isEmpty ? agency.ownerSkill : craft.reduce(0, +) / Double(craft.count)
        return clamp(team * 0.7 + agency.reputation * 0.3, 0, 100)
    }

    static func priceShare(_ nerve: Nerve, quality: Double) -> Double { min(1, nerve.share * (0.9 + clamp(quality, 0, 100) / 500)) }

    public static let printShop = "City print shop"
    public static let printShopWho = "Run by the city, costs more"
    static let printShopQuality: Double = 40
    static let printShopMarkup = 1.3
    static let jobsPerHead = 2
    public static let places = 3
    static let listingKey = "adOffer"

    public static func capacity(_ s: GameState, _ agency: Company) -> Int {
        let team = s.staff(of: agency).filter { craftRoles.contains($0.role) }.count
        return max(1, team * jobsPerHead)
    }

    public static func listing(_ co: Company) -> Listing? {
        let v = co.value(listingKey)
        guard !v.isNull, let nerve = Nerve(rawValue: v["nerve"].string), v["price"].double > 0, v["jobs"].int > 0 else { return nil }
        return Listing(nerve: nerve, price: v["price"].double, jobs: v["jobs"].int)
    }

    public static func setListing(_ s: inout GameState, agencyID: Int, listing: Listing?) -> String? {
        guard let i = s.companyIndex(agencyID), s.companies[i].type == trade else { return "That agency no longer exists." }
        guard let listing else {
            s.companies[i].set(listingKey, .null)
            return nil
        }
        guard listing.price > 0 else { return "Set a price first." }
        let most = capacity(s, s.companies[i])
        guard (1...most).contains(listing.jobs) else { return "Your team can do \(most) a week at most." }
        s.companies[i].set(listingKey, .object(["nerve": .string(listing.nerve.rawValue), "price": .number(listing.price), "jobs": .number(Double(listing.jobs))]))
        return nil
    }

    public static func priceChoices(_ cur: Currency) -> [Double] { [500, 1_500, 4_000, 10_000, 25_000].map { cur.tidy(cur.scaledPrice($0)) } }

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

    private static func split(_ w: World, _ co: Company, _ bd: Trade, _ channels: [MarketingChannel], brief: Brief, nerve: Nerve, price: Double,
                              used: Set<String>, tables: MarketingTables) -> [String: Double] {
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
        let total = picks.reduce(0) { $0 + $1.1 }
        var split: [String: Double] = [:]
        for (c, v) in picks { split[c.id] = jsRound(weekly * (total > 0 ? v / total : 1 / Double(picks.count))) }
        return split
    }

    public static func offers(_ s: GameState, companyID: Int, brief: Brief, data: GameData, tables: MarketingTables) -> [Offer] {
        guard let co = s.company(companyID), let bd = data.catalog[co.type], brief.budget > 0 else { return [] }
        let w = World(state: s, data: data)
        let channels = offeredChannels(co, w, tables: tables)
        guard !channels.isEmpty else { return [] }
        var used: Set<String> = []
        return Nerve.allCases.enumerated().map { (i: Int, nerve: Nerve) -> Offer in
            var roll = HashedRandom("agency:\(s.seed):\(s.week):\(companyID):\(i)")
            let lines = brief.goal.headlines
            let headline = lines[Int(roll.next() * Double(lines.count)) % lines.count]
            let colour = Int(roll.next() * 6) % 6
            let reach = jsRound(brief.budget * nerve.share / printShopMarkup)
            let weeklyByChannel = split(w, co, bd, channels, brief: brief, nerve: nerve, price: reach, used: used, tables: tables)
            used.formUnion(weeklyByChannel.keys)
            let media = weeklyByChannel.values.reduce(0, +) * Double(nerve.weeks)
            let surcharge = jsRound(media * (printShopMarkup - 1))
            return Offer(id: i, agency: printShop, person: printShopWho, ownCompanyID: nil, nerve: nerve, headline: headline, colour: colour,
                         weeks: nerve.weeks, price: media + surcharge, channels: weeklyByChannel, quality: printShopQuality, surcharge: surcharge)
        }
    }

    public static func filled(shop: [Offer], players: [Offer]) -> [Offer] {
        let chosen = Array(players.prefix(places))
        let styles = Set(chosen.map(\.nerve))
        let spare = shop.filter { !styles.contains($0.nerve) } + shop.filter { styles.contains($0.nerve) }
        let all = chosen + spare.prefix(places - chosen.count)
        return all.enumerated().map { (i: Int, o: Offer) -> Offer in
            var placed = o
            placed.id = i
            return placed
        }
    }

    public struct Bid: Equatable, Sendable {
        public var id: String
        public var agency: String
        public var nerve: Nerve
        public var price: Double
        public var quality: Double
        public var rating: Double?
        public var ratings: Int
        public var jobs: Int
        public init(id: String, agency: String, nerve: Nerve, price: Double, quality: Double, rating: Double? = nil, ratings: Int = 0, jobs: Int = 0) {
            self.id = id; self.agency = agency; self.nerve = nerve; self.price = price; self.quality = quality; self.rating = rating; self.ratings = ratings; self.jobs = jobs
        }

        var by: String {
            let done = jobs == 1 ? "1 job" : "\(jobs) jobs"
            guard let rating, ratings > 0 else { return jobs > 0 ? "A player's agency, \(done) done" : "A new player's agency" }
            return "A player's agency, \(NumberStyle.home.rating(rating)) of 5 from \(done)"
        }
    }

    public static func offer(_ s: GameState, companyID: Int, brief: Brief, bid: Bid, slot: Int, data: GameData, tables: MarketingTables) -> Offer? {
        guard let co = s.company(companyID), let bd = data.catalog[co.type], bid.price > 0 else { return nil }
        let w = World(state: s, data: data)
        let channels = offeredChannels(co, w, tables: tables)
        guard !channels.isEmpty else { return nil }
        let weeklyByChannel = split(w, co, bd, channels, brief: brief, nerve: bid.nerve, price: bid.price, used: [], tables: tables)
        var roll = HashedRandom("agency:bid:\(bid.id)")
        let lines = brief.goal.headlines
        let headline = lines[Int(roll.next() * Double(lines.count)) % lines.count]
        return Offer(id: slot, agency: bid.agency, person: bid.by, ownCompanyID: nil, nerve: bid.nerve, headline: headline, colour: Int(roll.next() * 6) % 6,
                     weeks: bid.nerve.weeks, price: bid.price, channels: weeklyByChannel, quality: bid.quality, orderID: bid.id)
    }

    public static func receiveFee(_ s: inout GameState, agencyID: Int, amount: Double, client: String) {
        Payments.companyReceives(&s, companyID: agencyID, amount: amount, category: "rev", label: "Marketing for \(client)")
    }

    public static func rate(_ s: inout GameState, companyID: Int, stars: Int) -> Bool {
        guard let i = s.companyIndex(companyID), var c = campaign(s.companies[i]), c.done, c.rating == nil, (1...5).contains(stars) else { return false }
        c.rating = stars
        keep(c, in: &s.companies[i])
        if let own = c.ownCompanyID, let k = s.companyIndex(own) {
            s.companies[k].reputation = clamp(s.companies[k].reputation + Double(stars - 3), 0, 100)
        }
        return true
    }

    public static func running(_ co: Company) -> [(channel: String, weekly: Double)] {
        co.value(CompanyKey.marketing).object.sorted { $0.key < $1.key }.compactMap { k, v in v["b"].double > 0 ? (k, v["b"].double) : nil }
    }

    public static func launch(_ s: inout GameState, companyID: Int, brief: Brief, offer: Offer) -> String? {
        guard let i = s.companyIndex(companyID) else { return "That company no longer exists." }
        var co = s.companies[i]
        guard running(co).isEmpty else { return "Stop what is running now first." }
        guard !offer.channels.isEmpty else { return "This agency has nothing to offer here." }
        if offer.surcharge > 0 {
            Payments.companyPays(&s, companyID: companyID, amount: offer.surcharge, category: "mkt", label: offer.agency)
            co = s.companies[i]
        }
        let odds = offer.nerve.odds
        let craft = (offer.quality - 50) / 200 * (odds.upperBound - odds.lowerBound)
        let factor = clamp(s.random.range(odds.lowerBound, odds.upperBound) + craft, odds.lowerBound, odds.upperBound)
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
