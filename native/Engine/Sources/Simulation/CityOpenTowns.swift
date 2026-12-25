import Foundation
import GameCore
import Countries
import Property

public struct CityTownFact: Equatable, Sendable, Identifiable {
    public var id: String
    public var countryCode: String
    public var name: String
    public var home: Bool
    public var capital: Bool
    public var starts: Bool
    public var extra: Bool
    public var businesses: Int
    public var properties: Int

    public init(id: String, countryCode: String, name: String, home: Bool = false, capital: Bool = false, starts: Bool = false, extra: Bool = false,
                businesses: Int = 0, properties: Int = 0) {
        self.id = id
        self.countryCode = countryCode
        self.name = name
        self.home = home
        self.capital = capital
        self.starts = starts
        self.extra = extra
        self.businesses = businesses
        self.properties = properties
    }
}

public enum CityTownOpening: Equatable, Sendable {
    case open
    case announced(Double)
    case after(String)
}

public struct CityTownRow: Equatable, Sendable, Identifiable {
    public var fact: CityTownFact
    public var opening: CityTownOpening
    public var next: Bool

    public init(fact: CityTownFact, opening: CityTownOpening, next: Bool = false) {
        self.fact = fact
        self.opening = opening
        self.next = next
    }

    public var id: String { fact.id }
    public var name: String { fact.name }
    public var countryCode: String { fact.countryCode }
    public var open: Bool { opening == .open }
    public var mine: Bool { fact.businesses > 0 || fact.properties > 0 }
    public var canSettle: Bool { open || mine }
    public var canChoose: Bool { canSettle || fact.home }

    public static func rows(_ facts: [CityTownFact], reads: [String: CityCountryRead] = [:]) -> [CityTownRow] {
        var countries: [String] = []
        for fact in facts where !countries.contains(fact.countryCode) { countries.append(fact.countryCode) }
        return countries.flatMap { code -> [CityTownRow] in
            let towns = facts.filter { $0.countryCode == code }
            let read = reads[code].flatMap { answer in answer.cities.contains { $0.open } ? answer : nil }
            let isOpen: (CityTownFact) -> Bool = { town in
                read.map { answer in answer.cities.contains { $0.city == town.id && $0.open } } ?? town.starts
            }
            var front = towns.last(where: isOpen)?.name
            var waiting = true
            var made: [CityTownRow] = []
            for town in towns {
                guard !isOpen(town) else {
                    made.append(CityTownRow(fact: town, opening: .open))
                    continue
                }
                var opening = CityTownOpening.after(front ?? town.name)
                if let announced = read?.next, announced.city == town.id { opening = .announced(announced.opensAt) }
                made.append(CityTownRow(fact: town, opening: opening, next: waiting))
                waiting = false
                front = town.name
            }
            return made.filter(\.canChoose) + made.filter { !$0.canChoose }
        }
    }
}

public extension Array where Element == CityTownRow {
    func town(_ id: String) -> CityTownRow? { first { $0.id == id } }

    func forMap(home: String, offers: Set<String> = []) -> [CityTownRow] {
        filter { $0.mine || ($0.countryCode == home && ($0.open || $0.fact.home || $0.next || offers.contains($0.id))) }
    }

    func forLand(home: String) -> [CityTownRow] {
        filter { $0.countryCode == home && (!$0.fact.extra || $0.fact.home) }
    }

    func forFounding(home: String) -> [CityTownRow] {
        filter { $0.countryCode == home }
    }

    func landing(_ wanted: String) -> String {
        guard let row = town(wanted), !row.canSettle, let free = first(where: \.canSettle) else { return wanted }
        return free.id
    }

    func shown(_ wanted: String, asked: Bool) -> String {
        asked && town(wanted)?.canChoose == true ? wanted : landing(wanted)
    }
}

public struct CityTownsPlan: Equatable, Sendable {
    public var open: [CityTownRow]
    public var held: [CityTownRow]
    public var home: [CityTownRow]
    public var next: CityTownRow?
    public var later: [CityTownRow]

    public init(_ rows: [CityTownRow]) {
        open = rows.filter(\.open)
        held = rows.filter { !$0.open && $0.mine }
        home = rows.filter { !$0.open && !$0.mine && $0.fact.home }
        next = rows.first { $0.next && !$0.open && !$0.mine && !$0.fact.home }
        let shown = next?.id
        later = rows.filter { !$0.open && !$0.mine && !$0.fact.home && $0.id != shown }
    }
}

public enum CityTownText {
    public static let busyPercent = 85
    public static let nothing = "You have nothing here yet"
    static let separator = " \u{00B7} "

    public static func parts(_ fact: CityTownFact) -> [String] {
        var parts: [String] = []
        if fact.home { parts.append("Your home") }
        if fact.capital { parts.append("Capital") }
        if fact.businesses > 0 { parts.append(fact.businesses == 1 ? "1 business" : "\(fact.businesses) businesses") }
        if fact.properties > 0 { parts.append(fact.properties == 1 ? "1 property" : "\(fact.properties) properties") }
        return parts
    }

    public static func wait(_ opening: CityTownOpening, date: (Double) -> String) -> String? {
        switch opening {
        case .open: return nil
        case .announced(let seconds): return "Opens \(date(seconds))"
        case .after(let town): return "Opens when \(town) is full"
        }
    }

    public static func detail(_ row: CityTownRow, date: (Double) -> String) -> String {
        let said = parts(row.fact) + [wait(row.opening, date: date)].compactMap { $0 }
        return said.isEmpty ? nothing : said.joined(separator: separator)
    }

    public static func headline(open: [CityTownRow]) -> String {
        if open.count == 1 { return "Only \(open[0].name) is open now" }
        let words = [2: "Two", 3: "Three", 4: "Four", 5: "Five"]
        return "\(words[open.count] ?? "\(open.count)") cities are open"
    }

    public static func card(_ row: CityTownRow) -> String {
        var said: [String] = []
        if row.fact.capital { said.append("The capital.") }
        let held = row.fact.businesses + row.fact.properties
        if held == 0 {
            said.append(row.fact.home ? "Your home town." : "Nothing here is yours yet.")
        } else {
            if row.fact.businesses > 0 { said.append(row.fact.businesses == 1 ? "1 business of yours." : "\(row.fact.businesses) businesses of yours.") }
            if row.fact.properties > 0 { said.append(row.fact.properties == 1 ? "1 property of yours." : "\(row.fact.properties) properties of yours.") }
        }
        return said.joined(separator: " ")
    }

    public static func held(_ row: CityTownRow) -> String {
        let count = row.fact.businesses + row.fact.properties
        return count == 1 ? "Opens later. Your 1 place there stays yours" : "Opens later. Your \(count) places there stay yours"
    }

    public static func next(_ row: CityTownRow, reads: [String: CityCountryRead], date: (Double) -> String) -> String {
        if case .after(let town) = row.opening {
            let full = reads[row.countryCode]?.cities.filter { $0.open }.compactMap { $0.occupancy }
            if let now = full?.min() { return "When \(town) is \(busyPercent) of 100 full. The least full open city is at \(now)" }
            return "When \(town) is \(busyPercent) of 100 full"
        }
        return wait(row.opening, date: date) ?? ""
    }

    public static func later(_ rows: [CityTownRow]) -> String {
        let names = rows.prefix(2).map(\.name)
        let rest = rows.count - names.count
        if rest > 0 { return names.joined(separator: ", ") + " and \(rest) more" }
        return names.joined(separator: " and ")
    }

    public static func closed(_ row: CityTownRow, date: (Double) -> String) -> String? {
        switch row.opening {
        case .open: return nil
        case .announced(let seconds): return "\(row.name) opens \(date(seconds)). What you have here stays yours."
        case .after(let town): return "\(row.name) opens when \(town) is full. What you have here stays yours."
        }
    }
}

public extension GameEngine {
    func cityTownFacts(map: PropertyMapRead? = nil) -> [CityTownFact] {
        let held = map ?? propertyMap()
        let home = state.homeCountryCode
        let running = state.companies.filter { $0.status.isLive }
        var codes: [String] = [home]
        for code in running.map(\.countryCode) + held.cities.map(\.countryCode) where !codes.contains(code) { codes.append(code) }
        return codes.flatMap { code -> [CityTownFact] in
            guard let country = data.countries[code] else { return [] }
            let start = country.startCity?.id
            return country.openingOrder.map { city in
                CityTownFact(id: city.id, countryCode: code, name: city.name, home: code == home && city.id == state.player.cityID,
                             capital: CityLayout.isCapital(country: code, city: city.id), starts: city.id == start, extra: city.isExtra,
                             businesses: running.filter { $0.countryCode == code && $0.cityID == city.id }.count,
                             properties: held.cities.filter { $0.countryCode == code && $0.id == city.id }.reduce(0) { sum, town in
                                 sum + town.districts.reduce(0) { $0 + $1.items.count }
                             })
            }
        }
    }
}
