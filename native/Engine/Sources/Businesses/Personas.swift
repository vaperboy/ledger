import Foundation
import GameCore
import Countries

public struct Persona: Identifiable, Equatable, Hashable, Sendable {
    public var id: String
    public var name: String
    public var company: String
    public var trade: String
    public var countryCode: String

    public init(id: String, name: String, company: String, trade: String = "", countryCode: String = "") {
        self.id = id; self.name = name; self.company = company; self.trade = trade; self.countryCode = countryCode
    }

    public var isNamed: Bool { !id.isEmpty && !name.isEmpty && !company.isEmpty }
    public var isLocal: Bool { id.hasPrefix(Personas.localPrefix) }
}

public enum Personas {
    public static let localPrefix = "npc-"

    public static func person(_ seed: String, country: Country, family: String = "svc", trade: String = "") -> Persona {
        var h = HashedRandom("persona:" + seed)
        let first = pick(country.firstNames, &h, fallback: "Alex")
        let last = pick(country.lastNames, &h, fallback: "Berg")
        var r = DeterministicRandom(seed: Int(h.next() * 1_000_000_000))
        let company = CompanySetup.generateName(country: country, family: family, &r)
        return Persona(id: localID(seed), name: first + " " + last, company: company, trade: trade, countryCode: country.code)
    }

    public static func contact(_ seed: String, at company: String, country: Country, trade: String = "") -> Persona {
        var p = person(seed, country: country, trade: trade)
        if !company.isEmpty { p.company = company }
        return p
    }

    public static func player(id: String, name: String, company: String, seed: String, country: Country, trade: String = "") -> Persona {
        let local = contact(seed, at: company, country: country, trade: trade)
        let named = name.trimmingCharacters(in: .whitespaces)
        guard !id.isEmpty, !named.isEmpty else { return local }
        return Persona(id: id, name: named, company: company.isEmpty ? local.company : company, trade: trade, countryCode: country.code)
    }

    static func localID(_ seed: String) -> String {
        var hash: UInt64 = 14695981039346656037
        for unit in seed.utf8 {
            hash ^= UInt64(unit)
            hash = hash &* 1099511628211
        }
        return localPrefix + String(hash, radix: 16)
    }

    static func pick(_ list: [String], _ h: inout HashedRandom, fallback: String) -> String {
        list.isEmpty ? fallback : list[Int(h.next() * Double(list.count)) % list.count]
    }
}
