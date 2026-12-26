import Foundation
import GameCore
import Countries
import Employees

public extension FootballModel {
    enum Position: String, CaseIterable, Sendable { case goalkeeper = "Goalkeeper", defender = "Defender", midfielder = "Midfielder", forward = "Forward" }

    struct Player: Equatable, Identifiable, Sendable {
        public var id: Int
        public var name: String
        public var position: Position
        public var number: Int
        public var age: Int
        public var skill: Int
        public var points: Double
        public var extraShare: Double
        public var until: Int
        public var weeksLeft = 0
        public var wage = 0.0
        public var face: String? = nil

        var json: JSONValue {
            .object(["id": .number(Double(id)), "n": .string(name), "pos": .string(position.rawValue), "no": .number(Double(number)), "age": .number(Double(age)),
                     "sk": .number(Double(skill)), "pts": .number(points), "xw": .number(extraShare), "until": .number(Double(until))])
        }
        init(id: Int, name: String, position: Position, number: Int, age: Int, skill: Int, points: Double, extraShare: Double, until: Int) {
            self.id = id; self.name = name; self.position = position; self.number = number; self.age = age
            self.skill = skill; self.points = points; self.extraShare = extraShare; self.until = until
        }
        init(_ j: JSONValue) {
            self.init(id: j["id"].int, name: j["n"].string, position: Position(rawValue: j["pos"].string) ?? .midfielder, number: j["no"].int, age: j["age"].int,
                      skill: j["sk"].int, points: j["pts"].double, extraShare: j["xw"].double, until: j["until"].int)
        }
    }

    static let squadFloor = 16
    private static let squadShape: [(position: Position, numbers: [Int])] = [
        (.goalkeeper, [1, 13]), (.defender, [2, 3, 4, 5, 12, 14, 15]), (.midfielder, [6, 7, 8, 10, 16, 17, 18]), (.forward, [9, 11, 19, 20]),
    ]

    internal static func squadRandom(_ key: String, seed: Int) -> DeterministicRandom {
        DeterministicRandom(state: toInt32(Double(hash("squad\(key).\(seed)")) * 2654435761.0))
    }

    private static func playerName(_ country: Country, _ used: Set<String>, _ r: inout DeterministicRandom) -> String {
        let male: [String] = country.firstNames.filter { FaceTraits.of(id: 0, name: $0, age: 25, countryCode: country.code).gender == "M" }
        let firsts: [String] = male.isEmpty ? country.firstNames : male
        var name = r.pick(firsts) + " " + r.pick(country.lastNames)
        var tries = 0
        while used.contains(name) && tries < 20 {
            name = r.pick(firsts) + " " + r.pick(country.lastNames)
            tries += 1
        }
        return name
    }

    internal static func clubStrengthBase(_ s: GameState, _ co: Company) -> Double {
        let club = findClub(s, id: co.value(CompanyKey.tradeModel)["club"].string)
        return clubBase(rank0: club?["rank0"].double ?? 0, n: readLeague(s, co.countryCode)?.t.count ?? 1)
    }

    internal static func squadExtra(_ s: GameState, _ co: Company, _ fm: JSONValue) -> Double {
        if fm["pl"].isNull { return fm["sq"].double }
        return fm["pl"].array.reduce(0) { $0 + $1["pts"].double } - clubStrengthBase(s, co)
    }

    internal static func players(_ s: GameState, _ co: Company, _ fm: JSONValue, country: Country) -> [Player] {
        if !fm["pl"].isNull { return fm["pl"].array.map { Player($0) } }
        var r = squadRandom("new\(fm["club"].string)", seed: s.seed)
        let total: Double = max(1, clubStrengthBase(s, co) + fm["sq"].double)
        var used: Set<String> = []
        var out: [Player] = []
        for group in squadShape {
            for number in group.numbers {
                let name = playerName(country, used, &r)
                used.insert(name)
                let age = r.int(17, 34)
                let skill = Int(saturating: clamp(total + r.gauss() * 6, 20, 96).rounded())
                var until = (co.openedWeek ?? 0) + r.int(20, 150)
                while until <= s.week { until += 104 }
                out.append(Player(id: out.count + 1, name: name, position: group.position, number: number, age: age, skill: skill, points: 0, extraShare: 0, until: until))
            }
        }
        let weight: Double = out.reduce(0) { $0 + Double($1.skill) }
        for k in out.indices { out[k].points = total * Double(out[k].skill) / weight }
        return out
    }

    internal static func storeSquad(_ list: [Player], _ fm: inout JSONValue) {
        fm["pl"] = .array(list.map { $0.json })
        fm["sq"] = .null
    }

    internal static func spread(_ delta: Double, over list: inout [Player]) {
        let unsigned: [Int] = list.indices.filter { list[$0].extraShare == 0 }
        let targets: [Int] = unsigned.isEmpty ? Array(list.indices) : unsigned
        for k in targets { list[k].points += delta / Double(targets.count) }
    }

    internal static func youth(for list: [Player], position: Position, number: Int, country: Country, skill: Int, week: Int, _ r: inout DeterministicRandom) -> Player {
        let name = playerName(country, Set(list.map { $0.name }), &r)
        return Player(id: (list.map { $0.id }.max() ?? 0) + 1, name: name, position: position, number: number, age: r.int(17, 19), skill: skill, points: 0, extraShare: 0, until: week + 156)
    }

    internal static func freeNumber(_ list: [Player]) -> Int {
        let taken = Set(list.map { $0.number })
        return (1...99).first { !taken.contains($0) } ?? 99
    }

    internal static func thinnest(_ list: [Player]) -> Position {
        var best = Position.forward
        var share = Double.greatestFiniteMagnitude
        for group in squadShape {
            let have = Double(list.filter { $0.position == group.position }.count) / Double(group.numbers.count)
            if have < share { share = have; best = group.position }
        }
        return best
    }

    internal static func newSigning(_ list: [Player], tier: Int, club: String, seed: Int, week: Int, country: Country) -> Player {
        var r = squadRandom("sign\(club).\(week).\(list.count)", seed: seed)
        let average: Double = list.isEmpty ? 50 : Double(list.reduce(0) { $0 + $1.skill }) / Double(list.count)
        let T = tiers[tier]
        let name = playerName(country, Set(list.map { $0.name }), &r)
        return Player(id: (list.map { $0.id }.max() ?? 0) + 1, name: name, position: thinnest(list), number: freeNumber(list), age: r.int(20, 30),
                      skill: Int(saturating: clamp(average + T.strength * 3, 20, 96).rounded()), points: T.strength, extraShare: T.wages, until: week + 156)
    }

    internal static func ageSquad(_ list: inout [Player], base: Double, seed: Int, club: String, week: Int, country: Country) {
        var r = squadRandom("season\(club).\(week)", seed: seed)
        let total: Double = list.reduce(0) { $0 + $1.points }
        for k in list.indices where list[k].extraShare != 0 { list[k].points *= 0.65; list[k].extraShare *= 0.65 }
        spread(base + (total - base) * 0.65 - list.reduce(0) { $0 + $1.points }, over: &list)
        for k in list.indices {
            list[k].age += 1
            if list[k].age > 35 {
                let old = list[k]
                var next = youth(for: list, position: old.position, number: old.number, country: country, skill: max(20, old.skill - 8), week: week, &r)
                next.points = old.points
                list[k] = next
            } else if list[k].until <= week + 1 {
                list[k].until = week + 52 * r.int(1, 3)
            }
        }
        while list.count < squadFloor {
            list.append(youth(for: list, position: thinnest(list), number: freeNumber(list), country: country, skill: 30, week: week, &r))
        }
    }

    static func squad(_ s: GameState, companyID: Int, data: GameData) -> [Player] {
        guard let co = s.company(companyID), co.type == "club", !co.value(CompanyKey.tradeModel).isNull, let country = data.countries[co.countryCode] else { return [] }
        let fm = co.value(CompanyKey.tradeModel)
        guard let club = findClub(s, id: fm["club"].string) else { return [] }
        var list = players(s, co, fm, country: country)
        let revenue = clubRevenue(clubValue: club["val"].double, div: fm["div"].int)
        let signed: Double = list.reduce(0) { $0 + $1.extraShare }
        let pool: Double = weeklyWages(share: max(0, fm["wage"].double + fm["xw"].double - signed), revenue: revenue)
        let weight: Double = max(1, list.reduce(0) { $0 + Double($1.skill) })
        var taken: Set<FaceKey> = []
        for k in list.indices {
            list[k].wage = pool * Double(list[k].skill) / weight + weeklyWages(share: list[k].extraShare, revenue: revenue)
            list[k].weeksLeft = max(0, list[k].until - s.week)
            let traits = FaceTraits.of(id: list[k].id, name: list[k].name, age: list[k].age, countryCode: country.code)
            if let key = FaceCatalog.pick(traits, style: .casual, salt: fm["club"].string, isTaken: { taken.contains($0) }) {
                taken.insert(key)
                list[k].face = key.string
            }
        }
        return list
    }

    static func coachFace(_ c: Coach, countryCode: String) -> String? {
        FaceCatalog.pick(FaceTraits.of(id: c.id, name: c.name, age: c.age, countryCode: countryCode), style: .suit, isTaken: { _ in false })?.string
    }
}
