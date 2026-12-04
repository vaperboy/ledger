import Foundation
import GameCore
import Countries
import Finance

public enum Suppliers {
    static let words: [(below: Double, word: String)] = [(8, "Stranger"), (22, "Acquaintance"), (36, "Familiar"), (50, "Friendly"), (64, "Close"), (78, "Good friend"), (92, "Close friend"), (101, "Best friend")]
    static let discounts: [Double] = [0, 0, 0.01, 0.03, 0.05, 0.08, 0.12, 0.17]

    static func index(_ r: Double) -> Int { words.firstIndex { r < $0.below } ?? 7 }
    public static func relationshipWord(_ r: Double) -> String { words[index(r)].word }
    public static func relationshipDiscount(_ r: Double) -> Double { discounts[index(r)] }

    public struct Vendor: Equatable, Sendable {
        public var id: String
        public var name: String
        public var owner: String
        public var quality: Double
        public var rating: Double
        public var relationship: Double
        public var relationshipWord: String
        public var discount: Double
    }

    static func homeCurrency(_ s: GameState, _ data: GameData) -> Currency {
        Currency(country: data.countries.resolve(s.homeCountryCode, orHome: s.homeCountryCode), rates: ExchangeRates(drift: s.exchangeRates.values))
    }

    static func nouns(_ data: GameData) -> JSONValue { data.catalog.tables.raw["FAM_NOUN"] }

    static func make(_ v: EquipmentMarket.Vendor, scope: String, _ s: GameState) -> Vendor {
        let r = relationship(s, v.id)
        let rating = jsRound(clamp(3.6 + v.quality * 2.2, 2.6, 4.8) * 10) / 10
        return Vendor(id: v.id, name: v.name, owner: v.owner, quality: v.quality, rating: rating,
                      relationship: r, relationshipWord: relationshipWord(r), discount: discount(s, scope: scope, vendorID: v.id))
    }

    public static func onePerCompany<T>(_ items: [T], company: (T) -> Int?, isCurrent: (T) -> Bool, isOpen: (T) -> Bool, cost: (T) -> Double) -> [(pick: T, modes: [T])] {
        var order: [Int] = []
        var byCompany: [Int: [T]] = [:]
        var loose: [T] = []
        for c in items {
            guard let id = company(c) else { loose.append(c); continue }
            if byCompany[id] == nil { order.append(id) }
            byCompany[id, default: []].append(c)
        }
        var out: [(pick: T, modes: [T])] = []
        for id in order {
            guard let all = byCompany[id] else { continue }
            let open = all.filter(isOpen)
            guard let pick = all.first(where: isCurrent) ?? open.min(by: { cost($0) < cost($1) }) ?? all.first else { continue }
            out.append((pick: pick, modes: open.count > 1 ? open : []))
        }
        return out + loose.map { (pick: $0, modes: []) }
    }

    public static func upkeepLine(_ bd: Trade) -> String? {
        SupplyMap.needs(bd.id).first { $0.line == "upkeep" || $0.line == "machines" }?.line
    }

    public static func vendor(_ s: GameState, id: String, scope: String = "eq", data: GameData) -> Vendor? {
        let p = id.split(separator: "-").map(String.init)
        guard p.count == 3, p[0] == "V", let i = Int(p[2]) else { return nil }
        let pool = EquipmentMarket.vendorPool(seed: s.seed, countryCode: p[1], countries: data.countries, nouns: nouns(data))
        return pool.indices.contains(i) ? make(pool[i].vendor, scope: scope, s) : nil
    }

    public static func known(_ s: GameState, data: GameData) -> [Vendor] {
        (s.rest[StateKey.vendorRelations]?.object.keys.sorted() ?? []).compactMap { vendor(s, id: $0, data: data) }.sorted { $0.relationship > $1.relationship }
    }

    public static func relationship(_ s: GameState, _ id: String) -> Double { s.rest[StateKey.vendorRelations]?[id]["r"].double ?? 0 }

    static func bump(_ s: inout GameState, _ id: String, by d: Double) {
        var vr = s.rest[StateKey.vendorRelations] ?? .object([:])
        var o = vr[id].isNull ? JSONValue.object(["r": 0, "w": .number(Double(s.week)), "meet": -99]) : vr[id]
        let r = o["r"].double
        o["r"] = .number(min(100, r + d * (1 - pow(r / 100, 1.6)) * (s.hasHeadOffice("proc") ? 1.4 : 1)))
        o["w"] = .number(Double(s.week))
        vr[id] = o
        s.rest[StateKey.vendorRelations] = vr
    }

    public static func bumpPublic(_ s: inout GameState, _ id: String, by d: Double) { bump(&s, id, by: d) }

    static func recordPurchase(_ s: inout GameState, vendorID id: String?, amount local: Double, priceIndex: Double = 1, big: Bool = false) {
        guard let id = id, local > 0 else { return }
        let amount = local / max(0.01, priceIndex)
        bump(&s, id, by: big ? min(3.5, max(0.3, amount / 120000)) : min(0.15, max(0.01, amount.squareRoot() / 4000)))
    }

    public enum MeetResult: Equatable, Sendable { case ok, wait, cash, unknown }

    public static func meet(_ s: inout GameState, vendorID id: String, data: GameData) -> MeetResult {
        guard let v = vendor(s, id: id, data: data) else { return .unknown }
        var vr = s.rest[StateKey.vendorRelations] ?? .object([:])
        let o = vr[id].isNull ? JSONValue.object(["r": 0, "w": .number(Double(s.week)), "meet": -99]) : vr[id]
        let cost = homeCurrency(s, data).scaledPrice(5000)
        let r = CounterpartMeeting.meet(&s, lastWeek: o["meet"].double, cost: cost, label: "Lunch with \(v.owner) of \(v.name)") { t in
            var o2 = o; o2["meet"] = .number(Double(t.week))
            vr[id] = o2; t.rest[StateKey.vendorRelations] = vr
            bump(&t, id, by: Double(t.random.int(5, 9)))
        }
        return r == .ok ? .ok : r == .wait ? .wait : .cash
    }

    public static func monthly(_ s: inout GameState) {
        guard var vr = s.rest[StateKey.vendorRelations], !vr.isNull else { return }
        for (id, o) in vr.object {
            if Double(s.week) - o["w"].double > 10 { var n = o; n["r"] = .number(max(0, o["r"].double - 0.8)); vr[id] = n }
        }
        s.rest[StateKey.vendorRelations] = vr
    }

    public static func discount(_ s: GameState, scope: String, vendorID id: String?) -> Double {
        guard let id = id, !id.isEmpty else { return 0 }
        return relationshipDiscount(relationship(s, id)) + (s.rest["agree"]?[scope].string == id ? 0.03 : 0)
    }

    public enum AgreeResult: Equatable, Sendable { case ok, cash, unknown }

    public static func agree(_ s: inout GameState, scope: String, vendorID: String?, data: GameData) -> AgreeResult {
        guard scope == "eq" else { return .unknown }
        let cost = homeCurrency(s, data).scaledPrice(9000)
        if s.cash < cost { return .cash }
        Payments.playerPays(&s, cost, label: "Board meeting and dinner")
        var a = s.rest["agree"] ?? .object([:])
        a[scope] = vendorID.map { .string($0) } ?? .null
        s.rest["agree"] = a
        if let id = vendorID { bump(&s, id, by: 2) }
        return .ok
    }

    public static func agreement(_ s: GameState, scope: String) -> String? {
        let v = s.rest["agree"]?[scope] ?? .null
        return v.isNull ? nil : v.string
    }

    public static func hasGoods(_ bd: Trade, _ co: Company) -> Bool {
        !(bd.costOfSales < 0.03 || ["fin", "energy", "rent", "club", "svc"].contains(bd.family) || co.type.hasPrefix("engcons") || co.type.hasPrefix("event"))
            && SupplyMap.stockLine(bd.id) != nil
    }

    public static func repairDiscount(_ s: GameState, company co: Company, data: GameData) -> Double {
        guard let bd = data.catalog[co.type], let line = upkeepLine(bd), let pc = PlayerSupply.contract(s, buyer: co.id, line: line) else { return 0 }
        return 1 - PlayerSupply.priceFactor(pc)
    }
}
