import Foundation
import GameCore
import Countries

public enum Reviews {
    public enum Cause: String, CaseIterable, Sendable {
        case soldOut, waited, quick, dear, fair, cheap, goodQuality, poorQuality, goodStaff, tiredStaff, late
        public var title: String {
            switch self {
            case .soldOut: return "Sold out"
            case .waited: return "Long wait"
            case .quick: return "No wait"
            case .dear, .fair, .cheap: return "Price"
            case .goodQuality, .poorQuality: return "Quality"
            case .goodStaff, .tiredStaff: return "Staff"
            case .late: return "Late"
            }
        }
        var praises: Bool { [.quick, .fair, .cheap, .goodQuality, .goodStaff].contains(self) }

        var lines: [String] {
            switch self {
            case .soldOut: return ["What I came for was sold out.", "Sold out again. I left with nothing.", "Came too late in the day, all gone.",
                                   "The one thing I wanted had run out.", "Empty shelves when I got there.", "Why open if it is all sold?"]
            case .waited: return ["Waited far too long to be served.", "The queue was out of hand.", "I stood in line and lost my whole break.",
                                  "So slow today. I nearly walked out.", "Too many people, not enough hands.", "Half the visit was waiting."]
            case .quick: return ["Served at once, no queue.", "In and out in no time.", "No waiting at all. Lovely.",
                                 "Quick, even on my lunch break.", "Walked straight up and was helped.", "Fast service, will come back."]
            case .dear: return ["Far too expensive for what you get.", "The price put me off.", "Costs more than it should.",
                                "I paid more than I wanted to.", "Too dear for every week.", "Overpriced for what it is."]
            case .fair: return ["Fair price for what you get.", "Paid what it is worth.", "No nasty surprise on the bill.",
                                "Sensible prices.", "Good money's worth.", "The price felt right."]
            case .cheap: return ["Very cheap and still good.", "Great prices.", "Cheaper than I expected.",
                                 "My wallet was happy.", "Hard to beat on price.", "Low prices, nothing to complain about."]
            case .goodQuality: return ["Really good quality.", "Better than I expected.", "You can tell it is done with care.",
                                       "Exactly what we hoped for.", "Top marks for what I got.", "Spot on, every part of it."]
            case .poorQuality: return ["The quality has not been good.", "Not up to scratch.", "I have had much better elsewhere.",
                                       "It felt cheaply done.", "What I got was poor.", "They need to do this properly."]
            case .goodStaff: return ["Friendly staff who knew their job.", "Staff really went the extra mile.", "The person serving me was great.",
                                     "Kind, helpful people.", "They took time to help me.", "You feel welcome with this team."]
            case .tiredStaff: return ["The staff looked worn out.", "Nobody had the energy to help.", "Tired faces and short answers.",
                                      "They seemed run off their feet.", "The team needs a rest.", "Service was flat and weary."]
            case .late: return ["The work was finished late.", "It took much longer than they said.", "We waited past the agreed day.",
                                "Deadlines seem to be a guess here.", "Done in the end, but not on time.", "Plan for delays with this lot."]
            }
        }

        var mildLines: [String] {
            switch self {
            case .soldOut: return ["Good, but one thing was sold out.", "Had to settle for second choice.", "Fine, though the shelves were thin."]
            case .waited: return ["Nice enough, but the wait dragged.", "Fine once I got to the front.", "Okay. The queue could be shorter."]
            case .dear: return ["Good, but quite expensive.", "Nice, though not cheap.", "Fine, but watch the price."]
            case .poorQuality: return ["It did the job, only just.", "Average. The quality could be better.", "Some of it was good, some not."]
            case .tiredStaff: return ["Fine, but the team seemed tired.", "Polite enough, just slow to smile.", "Okay, though the staff looked stretched."]
            case .late: return ["Good work, a bit behind time.", "Fine result after some waiting.", "Done well, though not on the day."]
            case .quick, .fair, .cheap, .goodQuality, .goodStaff: return []
            }
        }
    }

    static let positive = ["Happy with it.", "I will be back.", "Easy to recommend.", "A good visit.", "Pleased I tried it.",
                           "Nothing to complain about.", "Glad it is here.", "That went well."]
    static let middling = ["Okay, nothing special.", "Decent, but nothing to write home about.", "Fine, I suppose.", "Neither here nor there.",
                           "Good in parts.", "It was all right.", "Might come again, might not."]
    static let negative = ["Not for me.", "I expected more.", "Would not use again.", "A letdown.", "I will look elsewhere.",
                           "Not a good visit.", "Cannot say I enjoyed it."]

    public static let minimumShown = 3

    public struct Entry: Equatable, Sendable, Identifiable {
        public var id: Int
        public var week: Int
        public var stars: Int
        public var text: String
        public var age: Int
        public var female: Bool
        public var nameSeed: Int
        public var origin: String = ""
        public var cause: Cause? = nil
        public var isTourist: Bool { !origin.isEmpty }
    }

    static let holidayLines = ["On holiday here. ", "Found it while travelling. "]

    static func origins(_ c: Country) -> [(String, Double)] {
        c.pack["tourism"]["origins"].string.split(separator: ",").compactMap { p in
            let x = p.split(separator: ":"); guard x.count == 2, let w = Double(x[1]) else { return nil }
            return (String(x[0]), w)
        }
    }

    public static func touristShare(_ co: Company, data: GameData) -> Double {
        let country = data.countries.resolve(co.countryCode, orHome: co.countryCode)
        let c = country.pack["tourism"]["share"].isNull ? 0.1 : country.pack["tourism"]["share"].double
        return min(0.5, c * (data.balance.tourismShareByTrade[co.type] ?? 0.05))
    }

    public static func rate(_ bd: Trade) -> Double {
        if ["fin", "energy", "rent"].contains(bd.family) { return 0.0015 }
        let b2b: Set<String> = ["factory", "recycling", "printer", "engcons", "construction", "shipping", "trucking", "courier", "salmon", "farm", "mktg", "webdev", "staffing",
                                "acctfirm", "cons", "oilgas", "power", "fund"]
        return min(0.3, (b2b.contains(bd.id) ? 0.0015 : 0.006) * max(1, (bd.ticket / 40).squareRoot()))
    }

    static func weekly(_ s: inout GameState, _ i: Int, _ bd: Trade, data: GameData? = nil) {
        guard s.companies[i].status == .open, bd.family != "project", s.companies[i].lastWeek.units > 0 else { return }
        let u = s.companies[i].lastWeek.units
        let acc = s.companies[i].num("rvF") + min(u * rate(bd), 30 + 3 * u.squareRoot())
        let n = Int(saturating: acc.rounded(.down))
        s.companies[i].set("rvF", acc - Double(max(0, n)))
        if n > 0 { for _ in 0..<min(n, 60) { add(&s, i, bias: 0, data: data) } }
    }

    static let recentLines = 30

    static func happened(_ s: GameState, _ co: Company, price: Int) -> [Cause] {
        var out: [Cause] = []
        let week = co.lastWeek
        let soldOut = co.value(CompanyKey.lastDayLog)["lost"].double > 0
        if soldOut { out.append(.soldOut) }
        if co.hasLastWeek && week.capacity > 0 && week.demand > week.capacity * 1.05 { out.append(.waited) }
        if co.hasLastWeek && week.units > 0 && week.capacity > 0 && week.utilization < 0.7 && !soldOut { out.append(.quick) }
        out.append(price > 0 ? .dear : price < 0 ? .cheap : .fair)
        if co.quality >= 55 { out.append(.goodQuality) }
        if co.quality <= 45 { out.append(.poorQuality) }
        let team = s.staff(of: co)
        if !team.isEmpty {
            let tired = team.reduce(0) { $0 + $1.tiredness } / Double(team.count)
            let skills = team.compactMap { m in s.people[m.id].map { $0.skill + m.skillGain } }
            let skill = skills.isEmpty ? 0 : skills.reduce(0, +) / Double(skills.count)
            if tired >= 60 { out.append(.tiredStaff) }
            else if skill >= 55 { out.append(.goodStaff) }
        }
        return out
    }

    static func words(_ h: inout HashedRandom, stars: Int, causes: [Cause], used: Set<String>) -> (text: String, cause: Cause?) {
        var choices: [(Cause?, [String])] = []
        for cause in causes {
            if stars >= 4 && cause.praises { choices.append((cause, cause.lines)) }
            if stars <= 2 && !cause.praises { choices.append((cause, cause.lines)) }
            if stars == 3 && !cause.praises { choices.append((cause, cause.mildLines)) }
        }
        let plain = stars >= 4 ? positive : stars == 3 ? middling : negative
        let fresh = choices.map { ($0.0, $0.1.filter { !used.contains($0) }) }.filter { !$0.1.isEmpty }
        if !fresh.isEmpty {
            let group = fresh[Int(h.next() * Double(fresh.count)) % fresh.count]
            return (pick(&h, group.1), group.0)
        }
        let spare = plain.filter { !used.contains($0) }
        return spare.isEmpty ? ("", nil) : (pick(&h, spare), nil)
    }

    public static func add(_ s: inout GameState, _ i: Int, bias: Double, data: GameData? = nil, also: [Cause] = []) {
        let co = s.companies[i]
        let n = co.int(CompanyKey.reviewCount) + 1
        let mu = clamp(Pricing.rating(co) + bias, 1.2, 4.95)
        var h = HashedRandom("\(s.seed):rv:\(co.id):\(n)")
        let st = pickStar(&h, mu: mu)
        let price = data.map { $0.balance.priceLevel(multiplier: Pricing.companyPriceMultiplier(co, $0.balance)) } ?? co.priceLevel
        let used = Set(co.value("rv41").array.suffix(recentLines).map { base($0["tx"].string) })
        let written = words(&h, stars: st, causes: happened(s, co, price: price > 0 ? 1 : price < 0 ? -1 : 0) + also, used: used)
        var tx = written.text
        var origin = ""
        if let d = data, let c = d.countries[co.countryCode], h.next() < touristShare(co, data: d) {
            let list = origins(c).filter { $0.0 != co.countryCode && d.countries[$0.0] != nil }
            let tot = list.reduce(0) { $0 + $1.1 }
            if tot > 0 {
                var x = h.next() * tot
                for e in list { if x < e.1 { origin = e.0; break }; x -= e.1 }
                if origin.isEmpty { origin = list[0].0 }
                if !tx.isEmpty { tx = pick(&h, holidayLines) + tx }
            }
        }
        let sweet = 24 + Double(abs(co.type.hashValueStable) % 28) + (price > 0 ? 6 : price < 0 ? -4 : 0)
        let gz = (h.next() + h.next() + h.next() - 1.5) * 2
        var age = st >= 4 ? sweet + gz * 9 : st <= 2 ? sweet + (h.next() < 0.5 ? -1 : 1) * (10 + h.next() * 10) + gz * 6 : sweet + gz * 14
        age = jsRound(max(18, min(78, age)))
        let sum0 = co.value("rvS").isNull ? Pricing.rating(co) * Double(co.int(CompanyKey.reviewCount)) : co.num("rvS")
        var list = co.value("rv41").array
        var entry: [String: JSONValue] = ["c": .number(Double(n)), "w": .number(Double(s.week)), "st": .number(Double(st)), "tx": .string(tx), "a": .number(age),
                                          "f": .bool(h.next() < 0.5), "k": .number(Double(Int(h.next() * 1_000_000))), "o": .string(origin)]
        if let cause = written.cause { entry["r"] = .string(cause.rawValue) }
        list.append(.object(entry))
        if list.count > 200 { list.removeFirst(list.count - 200) }
        s.companies[i].set(CompanyKey.reviewCount, n)
        s.companies[i].set("rvS", sum0 + Double(st))
        s.companies[i].set("rv41", .array(list))
        if st >= 5 && n % 3 == 0 { s.note("A 5-star review for \(co.name).", tone: "good", companyID: co.id) }
        else if st <= 1 { s.note("An unhappy review for \(co.name).", tone: "bad", companyID: co.id) }
    }

    static func pick(_ h: inout HashedRandom, _ list: [String]) -> String { list[Int(h.next() * Double(list.count)) % list.count] }

    static func starDistribution(_ mu: Double) -> [Double] {
        let w = (1...5).map { s -> Double in exp(-pow(Double(s) - mu, 2) / 1.5) + (s == 1 ? 0.05 : 0) + (s == 5 ? 0.06 : 0) }
        let t = w.reduce(0, +)
        return w.map { $0 / t }
    }

    static func pickStar(_ h: inout HashedRandom, mu: Double) -> Int {
        var x = h.next()
        for (k, p) in starDistribution(mu).enumerated() { if x < p { return k + 1 }; x -= p }
        return 5
    }

    public static func count(_ co: Company) -> Int { co.int(CompanyKey.reviewCount) }

    public static func rating(_ co: Company) -> Double {
        let n = co.int(CompanyKey.reviewCount)
        return n > 0 && !co.value("rvS").isNull ? jsRound(co.num("rvS") / Double(n) * 10) / 10 : Pricing.rating(co)
    }

    static func base(_ text: String) -> String {
        for prefix in holidayLines where text.hasPrefix(prefix) { return String(text.dropFirst(prefix.count)) }
        return text
    }

    public static func latest(_ co: Company, limit: Int = 30) -> [Entry] {
        var seen: Set<String> = []
        var out: [Entry] = []
        for r in co.value("rv41").array.reversed() {
            if out.count >= limit { break }
            let text = r["tx"].string
            guard !text.isEmpty, seen.insert(base(text)).inserted else { continue }
            out.append(Entry(id: r["c"].int, week: r["w"].int, stars: r["st"].int, text: text, age: r["a"].int, female: r["f"].bool, nameSeed: r["k"].int,
                             origin: r["o"].string, cause: Cause(rawValue: r["r"].string)))
        }
        return out
    }

    public static func histogram(_ co: Company) -> [Int] {
        var h = [0, 0, 0, 0, 0]
        for r in co.value("rv41").array { let st = r["st"].int; if (1...5).contains(st) { h[st - 1] += 1 } }
        return h
    }

    public static func reviewerName(_ e: Entry, country: Country) -> String {
        var h = HashedRandom("name:\(e.nameSeed)")
        let first = country.firstNames.isEmpty ? "Alex" : country.firstNames[Int(h.next() * Double(country.firstNames.count)) % country.firstNames.count]
        let last = country.lastNames.isEmpty ? "Smith" : country.lastNames[Int(h.next() * Double(country.lastNames.count)) % country.lastNames.count]
        return first + " " + String(last.prefix(1)) + "."
    }

    public static func word(_ r: Double) -> String {
        r >= 4.6 ? "Outstanding" : r >= 4.2 ? "Very good" : r >= 3.8 ? "Good" : r >= 3.4 ? "Decent" : r >= 3 ? "Mixed" : r >= 2.5 ? "Poor" : "Avoid"
    }

    public static func competitorRating(seed: Int, competitorID: Int, size: Double) -> Double {
        var h = HashedRandom("\(seed):rr:\(competitorID)")
        return jsRound(clamp(2.6 + h.next() * 1.9 + (size - 1) * 0.4, 1.8, 4.8) * 10) / 10
    }

    public static func competitorReviewCount(_ bd: Trade, size: Double, week: Int) -> Int {
        let per = min(((bd.normalDemand == 0 ? 30 : bd.normalDemand) * 7) * size * 0.5, 600) * rate(bd)
        return Int(saturating: ((80 + Double(week)) * per * 0.6).rounded(.down))
    }
}

extension String {
    var hashValueStable: Int { var h = 0; for u in unicodeScalars { h = (h &* 31 &+ Int(u.value)) % 1000 }; return h }
}
