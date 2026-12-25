import Foundation
import GameCore
import Countries
import ComputerPlayers

public enum Competitors {
    public static let membersKey = "cp"
    public static let unnamedKey = "ax"
    static let newEntrantStep = 0.015
    static let cutFloor = 0.8
    static let priceCeiling = 1.35
    static let indexRange: ClosedRange<Double> = 0.78...1.25
    public static let troubleFortune = 0.35

    public struct Member: Identifiable, Equatable, Sendable {
        public var id: Int
        public var playerID: String
        public var companyName: String
        public var ownerName: String
        public var isComputer: Bool
        public var cheapEntrant: Bool
        public var size: Double
        public var strength: Double
        public var aggression: Double
        public var priceFactor: Double
        public var fortune: Double
        public var sinceWeek: Int
        public var placeID: String = ""
        public var health: BusinessHealth { BusinessHealth.competitor(fortune: fortune, trouble: troubleFortune) }
        public var inTrouble: Bool { fortune <= troubleFortune }
    }

    public static func key(_ co: Company) -> String { co.type + "|" + co.cityID }

    public static func stableID(playerID: String, key: String) -> Int { Int(HashedRandom.first("id:" + playerID + "|" + key) * 1_000_000_000) + 1 }

    public static func members(_ s: GameState, key: String) -> [Member] { members(s.rest[StateKey.cityMarkets]?[key] ?? .null, key: key) }

    public static func members(_ s: GameState, for co: Company) -> [Member] { members(s, key: key(co)) }

    static func members(_ m: JSONValue, key: String) -> [Member] {
        var out = m[membersKey].array.map { read($0, key: key) }
        if !m["dis"].isNull { out.append(readCheapEntrant(m["dis"], key: key)) }
        return out
    }

    static func read(_ j: JSONValue, key: String) -> Member {
        Member(id: stableID(playerID: j["pid"].string, key: key), playerID: j["pid"].string, companyName: j["nm"].string, ownerName: j["ow"].string, isComputer: !j["re"].bool,
               cheapEntrant: false, size: j["sz"].double, strength: j["st"].double, aggression: j["ag"].double, priceFactor: j["pf"].double, fortune: j["fo"].double, sinceWeek: j["w0"].int, placeID: j["at"].string)
    }

    static func readCheapEntrant(_ d: JSONValue, key: String) -> Member {
        Member(id: stableID(playerID: d["pid"].string, key: key), playerID: d["pid"].string, companyName: d["name"].string, ownerName: d["ow"].string, isComputer: true, cheapEntrant: true,
               size: 1, strength: 0.7, aggression: 0.9, priceFactor: clamp(1 - d["depth"].double, cutFloor - 0.2, 1), fortune: 1.2, sinceWeek: d["w0"].int)
    }

    public static func profiles(countryCode: String, seed: Int) -> [ComputerPlayerProfile] {
        ComputerPlayerSeeder.competitorProfiles(countryCode: countryCode, seed: seed)
    }

    static func cityName(_ co: Company, _ data: GameData) -> String { data.countries.city(co.cityID, preferring: co.countryCode)?.city.name ?? "town" }

    static func companyName(_ s: GameState, profile: ComputerPlayerProfile, key: String, trade bd: Trade, country: Country, taken: Set<String>) -> String {
        var name = ""
        for attempt in 0..<40 {
            var r = DeterministicRandom(seed: Int(HashedRandom.first("\(s.seed):cpn:\(profile.id):\(key):\(attempt)") * 1_000_000_000))
            name = CompanySetup.generateName(country: country, family: bd.family, trade: bd.id, &r)
            if !taken.contains(name) { break }
        }
        return name
    }

    static func ownerName(_ profile: ComputerPlayerProfile, data: GameData) -> String { ComputerLandlords.displayName(profile.owner, countries: data.countries) }

    static func makeMember(_ s: GameState, profile: ComputerPlayerProfile, key: String, trade bd: Trade, country: Country, data: GameData, taken: Set<String>,
                           price: Double, anchor: Double, strength: Double, size: Double, fortune: Double) -> JSONValue {
        .object(["pid": .string(profile.id), "nm": .string(companyName(s, profile: profile, key: key, trade: bd, country: country, taken: taken)), "ow": .string(ownerName(profile, data: data)),
                 "sz": .number(size), "st": .number(strength), "ag": .number(jsRound((0.2 + 0.7 * profile.temperament.boldness) * 1000) / 1000), "pf": .number(price), "an": .number(anchor),
                 "fo": .number(fortune), "w0": .number(Double(s.week)), "re": false])
    }

    static func orderedProfiles(_ s: GameState, key: String, countryCode: String) -> [ComputerPlayerProfile] {
        profiles(countryCode: countryCode, seed: s.seed).sorted { a, b in
            let x = HashedRandom.first("\(s.seed):cpo:\(key):\(a.id)"), y = HashedRandom.first("\(s.seed):cpo:\(key):\(b.id)")
            return x != y ? x < y : a.id < b.id
        }
    }

    static func present(_ m: JSONValue) -> Set<String> {
        Set(m[membersKey].array.map { $0["pid"].string } + (m["dis"].isNull ? [] : [m["dis"]["pid"].string]))
    }

    static func takenNames(_ s: GameState, _ m: JSONValue) -> Set<String> {
        Set(m[membersKey].array.map { $0["nm"].string } + s.companies.map { $0.name })
    }

    public static func ensure(_ s: inout GameState, _ m: inout JSONValue, key: String, company co: Company, trade bd: Trade, data: GameData) {
        guard m[membersKey].isNull, !RealPlayers.isShared(s) else { return }
        let country = data.countries.resolve(co.countryCode, orHome: s.homeCountryCode)
        let order = orderedProfiles(s, key: key, countryCode: country.code)
        let want = min(order.count, max(1, Int(saturating: jsRound(m["n"].isNull ? 1 : m["n"].double))))
        let pi = m["pi"].isNull ? 1 : m["pi"].double
        let strength = m["str"].isNull ? 0.55 : m["str"].double
        var offsets: [Double] = (0..<want).map { HashedRandom.first("\(s.seed):cpf:\(key):\($0)") - 0.5 }
        let mean = offsets.reduce(0, +) / Double(max(1, want))
        offsets = offsets.map { ($0 - mean) * 0.12 }
        var list: [JSONValue] = []
        var taken = takenNames(s, m)
        for (k, profile) in order.prefix(want).enumerated() {
            var h = HashedRandom("\(s.seed):cpm:\(key):\(profile.id)")
            let size = jsRound((0.45 + h.next() * 1.05) * 100) / 100
            let member = makeMember(s, profile: profile, key: key, trade: bd, country: country, data: data, taken: taken, price: clamp(pi + offsets[k], cutFloor - 0.2, priceCeiling),
                                    anchor: 1 + offsets[k], strength: clamp(strength + (h.next() - 0.5) * 0.4, 0.1, 1.5), size: size, fortune: jsRound((0.7 + h.next() * 0.7) * 100) / 100)
            taken.insert(member["nm"].string)
            list.append(member)
        }
        m[membersKey] = .array(list)
        m[unnamedKey] = .number(Double(max(0, Int(saturating: jsRound(m["n"].isNull ? 1 : m["n"].double)) - list.count)))
        refresh(&m)
    }

    public static func refresh(_ m: inout JSONValue) {
        let list = m[membersKey].array
        guard !list.isEmpty else { return }
        let computers = list.filter { !$0["re"].bool }
        m["n"] = .number(Double(list.count) + m[unnamedKey].double)
        m["str"] = .number(list.reduce(0) { $0 + $1["st"].double } / Double(list.count))
        m["aggr"] = .number(list.reduce(0) { $0 + $1["ag"].double } / Double(list.count))
        if !computers.isEmpty { m["pi"] = .number(clamp(computers.reduce(0) { $0 + $1["pf"].double } / Double(computers.count), indexRange.lowerBound, indexRange.upperBound)) }
    }

    public static func drift(_ s: inout GameState, _ m: inout JSONValue) {
        let shock = s.random.gauss() * 0.003
        let demand = s.economy.demand - 1
        var list = m[membersKey].array
        for j in list.indices {
            if list[j]["re"].bool { continue }
            list[j]["pf"] = .number(clamp(list[j]["pf"].double + (list[j]["an"].double - list[j]["pf"].double) * 0.012 + shock, cutFloor - 0.2, priceCeiling))
            list[j]["fo"] = .number(clamp(list[j]["fo"].double + (1 - list[j]["fo"].double) * 0.02 + demand * 0.1, -1, 3))
        }
        m[membersKey] = .array(list)
        refresh(&m)
    }

    public static func followCut(_ m: inout JSONValue, to target: Double) -> Int? {
        var list = m[membersKey].array
        let meanAggression = max(0.01, m["aggr"].double)
        var leader: Int?
        for j in list.indices where !list[j]["re"].bool && list[j]["pf"].double > target {
            let weight = min(1, list[j]["ag"].double / meanAggression)
            list[j]["pf"] = .number(list[j]["pf"].double - (list[j]["pf"].double - target) * weight)
            if leader == nil || list[j]["ag"].double > list[leader!]["ag"].double { leader = j }
        }
        m[membersKey] = .array(list)
        refresh(&m)
        return leader
    }

    public static func raise(_ m: inout JSONValue, by step: Double) {
        var list = m[membersKey].array
        for j in list.indices where !list[j]["re"].bool { list[j]["pf"] = .number(min(priceCeiling, list[j]["pf"].double + step)) }
        m[membersKey] = .array(list)
        refresh(&m)
    }

    public static func cut(_ s: inout GameState, _ m: inout JSONValue, key: String, to target: Double, company co: Company, companies idxs: [Int], data: GameData) {
        let before = m["pi"].double
        guard let j = followCut(&m, to: max(cutFloor, target)) else { return }
        for i in idxs { MarketPressure.add(&s, i, kind: .response, amount: min(0.03, (before - m["pi"].double) * 0.3), weeks: 6) }
        let lead = m[membersKey].array[j]
        MarketEvents.log(&s, .priceResponse, title: "\(lead["nm"].string) cut prices in \(cityName(co, data))", detail: "Other businesses in the market are following.", companyID: co.id, tone: "bad")
        s.addMessage(from: "Market", title: "\(lead["nm"].string) cut prices in \(cityName(co, data))",
                     body: "\(lead["ow"].string) cut prices at \(lead["nm"].string) in \(cityName(co, data)), and other \((data.catalog[co.type]?.name ?? "local").lowercased()) businesses are following. Expect customers to compare.",
                     companyID: co.id, tone: "n")
    }

    @discardableResult
    public static func addComputer(_ s: inout GameState, _ m: inout JSONValue, key: String, company co: Company, trade bd: Trade, data: GameData) -> JSONValue? {
        guard !RealPlayers.isShared(s) else { return nil }
        let country = data.countries.resolve(co.countryCode, orHome: s.homeCountryCode)
        let inMarket = present(m)
        guard let profile = orderedProfiles(s, key: key, countryCode: country.code).first(where: { !inMarket.contains($0.id) }) else { return nil }
        let count = m[membersKey].array.count
        var h = HashedRandom("\(s.seed):cpe:\(key):\(s.week):\(profile.id)")
        let price = clamp(m["pi"].double - newEntrantStep * Double(count + 1), cutFloor, priceCeiling)
        let member = makeMember(s, profile: profile, key: key, trade: bd, country: country, data: data, taken: takenNames(s, m), price: price, anchor: 1,
                                strength: clamp(m["str"].double + (h.next() - 0.5) * 0.4, 0.1, 1.5), size: jsRound((0.45 + h.next() * 1.05) * 100) / 100, fortune: 1)
        m[membersKey] = .array(m[membersKey].array + [member])
        refresh(&m)
        return member
    }

    public static func enter(_ s: inout GameState, _ m: inout JSONValue, key: String, company co: Company, companies idxs: [Int], trade bd: Trade, data: GameData) {
        guard let member = addComputer(&s, &m, key: key, company: co, trade: bd, data: data) else { return }
        for i in idxs { MarketPressure.add(&s, i, kind: .launch, amount: 0.02, weeks: 8) }
        MarketEvents.log(&s, .competitorLaunch, title: "\(member["nm"].string) opens a new store", detail: "Next to \(co.name) in \(cityName(co, data)).", companyID: co.id, tone: "bad")
        s.note("\(member["ow"].string) opens \(member["nm"].string), a \(bd.name.lowercased()) in \(cityName(co, data)).", tone: "n")
    }

    public static func cheapEntrant(_ s: inout GameState, _ m: JSONValue, key: String, company co: Company, trade bd: Trade, data: GameData) -> JSONValue? {
        guard !RealPlayers.isShared(s) else { return nil }
        let country = data.countries.resolve(co.countryCode, orHome: s.homeCountryCode)
        let inMarket = present(m)
        guard let profile = orderedProfiles(s, key: key, countryCode: country.code).reversed().first(where: { !inMarket.contains($0.id) }) else { return nil }
        return .object(["pid": .string(profile.id), "nm": .string(companyName(s, profile: profile, key: key, trade: bd, country: country, taken: takenNames(s, m))), "ow": .string(ownerName(profile, data: data))])
    }

    public static func leave(_ s: inout GameState, _ m: inout JSONValue, company co: Company, data: GameData) {
        var list = m[membersKey].array
        guard !RealPlayers.isShared(s), list.count > 1, let j = list.indices.filter({ !list[$0]["re"].bool }).min(by: { (list[$0]["fo"].double, $0) < (list[$1]["fo"].double, $1) }) else { return }
        let gone = list.remove(at: j)
        m[membersKey] = .array(list)
        refresh(&m)
        s.note("\(gone["nm"].string) closes down in \(cityName(co, data)); \(gone["ow"].string) has run out of money.", tone: "good", companyID: co.id)
    }

    public static func syncReal(_ s: inout GameState, _ m: inout JSONValue, key: String, company co: Company, trade bd: Trade, data: GameData) {
        let real = RealPlayers.matching(s, key: key, trade: bd, countryCode: co.countryCode, data: data).filter { rc in !s.companies.contains { $0.name == rc.name } }
        if RealPlayers.isShared(s) { return readShared(&s, &m, key: key, real: real) }
        let names = Set(real.map { $0.name })
        let held = m[membersKey].array
        var list = held.filter { !$0["re"].bool || names.contains($0["nm"].string) }
        var joined: [JSONValue] = []
        for rc in real where !list.contains(where: { $0["re"].bool && $0["nm"].string == rc.name }) {
            joined.append(.object(["pid": .string("real:" + rc.owner), "nm": .string(rc.name), "ow": .string(rc.owner), "sz": .number(rc.size), "st": .number(clamp(0.3 + rc.size * 0.25, 0.1, 1.5)),
                                   "ag": 0.5, "pf": 1, "an": 1, "fo": 1, "w0": .number(Double(s.week)), "re": true]))
        }
        for newcomer in joined {
            if list.count >= held.count, let j = list.indices.filter({ !list[$0]["re"].bool }).min(by: { (list[$0]["fo"].double, $0) < (list[$1]["fo"].double, $1) }) { list.remove(at: j) }
            list.append(newcomer)
            s.note("\(newcomer["ow"].string) opens \(newcomer["nm"].string), a \(bd.name.lowercased()) in \(cityName(co, data)).", tone: "n")
        }
        guard list != held else { return }
        m[membersKey] = .array(list)
        while m[membersKey].array.count < held.count, addComputer(&s, &m, key: key, company: co, trade: bd, data: data) != nil {}
        refresh(&m)
    }

    public static let sharedLimit = 30

    public static let priceLevelStep = 0.08

    public static func priceFactor(level: Int) -> Double { 1 + Double(min(1, max(-1, level))) * priceLevelStep }

    static func sharedMember(_ rc: RealCompany, size: Double) -> JSONValue {
        let price = priceFactor(level: rc.priceLevel)
        var out: [String: JSONValue] = ["pid": .string("real:" + (rc.id.isEmpty ? rc.owner : rc.id)), "nm": .string(rc.name), "ow": .string(rc.owner), "sz": .number(size),
                                        "st": .number(clamp(0.3 + size * 0.25, 0.1, 1.5)), "ag": 0.5, "pf": .number(price), "an": .number(price), "fo": 1, "w0": 0, "re": true]
        if !rc.placeID.isEmpty { out["at"] = .string(rc.placeID) }
        return .object(out)
    }

    public static func readSharedMarkets(_ s: inout GameState, data: GameData) {
        guard RealPlayers.isShared(s), var markets = s.rest[StateKey.cityMarkets] else { return }
        var done: Set<String> = []
        for co in s.companies where co.status == .open && co.type != "club" {
            let key = key(co)
            guard done.insert(key).inserted, let bd = data.catalog[co.type], !markets[key].isNull else { continue }
            var m = markets[key]
            syncReal(&s, &m, key: key, company: co, trade: bd, data: data)
            markets[key] = m
        }
        s.rest[StateKey.cityMarkets] = markets
    }

    static func readShared(_ s: inout GameState, _ m: inout JSONValue, key: String, real: [RealCompany]) {
        let list = real.sorted { ($0.rank, $0.id, $0.name) < ($1.rank, $1.id, $1.name) }.prefix(sharedLimit).map { sharedMember($0, size: $0.size) }
        m[membersKey] = .array(list)
        m[unnamedKey] = 0
        m["dis"] = .null
        m["n"] = .number(Double(list.count))
        let asked = list.map { $0["pf"].double }
        m["pi"] = .number(asked.isEmpty ? 1 : clamp(asked.reduce(0, +) / Double(asked.count), indexRange.lowerBound, indexRange.upperBound))
        if list.isEmpty { m["str"] = 0.55; m["aggr"] = 0.5 }
        refresh(&m)
    }

    public static func hurt(_ s: inout GameState, companyName name: String, points: Double) -> Bool {
        guard var mk = s.rest[StateKey.cityMarkets] else { return false }
        for key in mk.object.keys.sorted() {
            var list = mk[key][membersKey].array
            guard let j = list.firstIndex(where: { $0["nm"].string == name }) else { continue }
            list[j]["fo"] = .number(max(-1, list[j]["fo"].double - points * 0.04))
            mk[key][membersKey] = .array(list)
            s.rest[StateKey.cityMarkets] = mk
            return true
        }
        return false
    }

    static func appeal(_ member: Member) -> Double {
        var a = 1 + (1 - member.priceFactor) * 0.6
        if member.fortune < 0.4 { a *= clamp(0.7 + 0.3 * (member.fortune + 0.6), 0.7, 1) } else if member.fortune > 2 { a *= 1.05 }
        return a
    }

    public static func price(_ co: Company, _ member: Member, _ w: World) -> Double {
        guard let bd = w.trade(co) else { return 0 }
        return Pricing.ticket(co, bd, w) / max(0.01, Pricing.priceIndex(co, w)) * member.priceFactor
    }

    public static func yearlyRevenue(_ bd: Trade, _ member: Member, _ w: World, _ co: Company) -> Double {
        (bd.normalDemand == 0 ? 1 : bd.normalDemand) * bd.ticket * (w.city(co)?.demand ?? 1) * member.size * 0.9 * 52
    }

    public static func value(_ bd: Trade, _ member: Member, _ w: World, _ co: Company) -> Double {
        let rev = yearlyRevenue(bd, member, w, co)
        return ((rev * (max(0.04, bd.margin) * 4.5 + 0.15)) / 1000).rounded() * 1000
    }

    public static func margin(_ bd: Trade, _ member: Member, seed: Int) -> Double {
        clamp(bd.margin + (HashedRandom.first("\(seed):m:\(member.id)") - 0.5) * 0.14, -0.12, 0.45)
    }

    public static func staffCount(_ bd: Trade, _ member: Member) -> Int { max(1, Int(saturating: jsRound(bd.standardStaff.reduce(0) { $0 + $1.count } * member.size))) }

    public static func priceLevel(_ member: Member) -> Int { member.priceFactor < 0.97 ? -1 : (member.priceFactor > 1.03 ? 1 : 0) }

    public static func sizeWord(_ member: Member) -> String { member.size >= 1.15 ? "Large" : member.size >= 0.7 ? "Medium" : "Small" }

    public static func isNewEntrant(_ member: Member, week: Int, opened: Int) -> Bool { member.sinceWeek > opened + 1 && week - member.sinceWeek <= 8 }
}
