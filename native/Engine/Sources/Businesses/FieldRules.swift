import Foundation
import GameCore
import Countries
import Production

public enum FieldRules {
    static let key = "fld"
    public static let restWeeks = 13
    public static let restedSoil = 1.15
    public static let soilFadePerWeek = 0.0025
    public static let overworkAfterWeeks = 52
    public static let soilWearPerWeek = 0.004
    public static let worstSoil = 0.92
    static let names = ["North field", "River field", "Barn field", "South field", "Hill field", "Meadow field", "East field", "Church field"]

    public struct Soil: Equatable, Sendable {
        public var quality = 1.0
        public var restedWeeks: Int?
        public var workedWeeks = 0
        public var resting: Bool { restedWeeks != nil }
        public init(quality: Double = 1.0, restedWeeks: Int? = nil, workedWeeks: Int = 0) {
            self.quality = quality
            self.restedWeeks = restedWeeks
            self.workedWeeks = workedWeeks
        }
    }

    public static func soil(_ s: GameState, lineID: Int) -> Soil {
        let j = s.rest[key]?[String(lineID)] ?? .null
        guard !j.isNull else { return Soil() }
        return Soil(quality: j["so"].double, restedWeeks: j["rw"].isNull ? nil : j["rw"].int, workedWeeks: j["ww"].int)
    }

    static func save(_ s: inout GameState, lineID: Int, _ soil: Soil) {
        var store = s.rest[key]?.object ?? [:]
        var j: [String: JSONValue] = ["so": .number(soil.quality), "ww": .number(Double(soil.workedWeeks))]
        if let rested = soil.restedWeeks { j["rw"] = .number(Double(rested)) }
        store[String(lineID)] = .object(j)
        s.rest[key] = .object(store)
    }

    @discardableResult
    public static func setResting(_ s: inout GameState, lineID: Int, resting: Bool) -> Bool {
        var now = soil(s, lineID: lineID)
        guard now.resting != resting else { return false }
        now.restedWeeks = resting ? 0 : nil
        save(&s, lineID: lineID, now)
        return true
    }

    public static func worked(_ soil: Soil) -> Soil {
        var next = soil
        if let rested = soil.restedWeeks {
            next.restedWeeks = rested + 1
            if rested + 1 >= restWeeks {
                next.quality = restedSoil
                next.restedWeeks = nil
                next.workedWeeks = 0
            }
            return next
        }
        next.workedWeeks += 1
        if next.quality > 1 { next.quality = max(1, next.quality - soilFadePerWeek) }
        else if next.workedWeeks > overworkAfterWeeks { next.quality = max(worstSoil, next.quality - soilWearPerWeek) }
        return next
    }

    @discardableResult
    public static func week(_ s: inout GameState, lineID: Int) -> Soil {
        let before = soil(s, lineID: lineID)
        save(&s, lineID: lineID, worked(before))
        return before
    }

    public static func name(seed: Int, position: Int) -> String {
        let start = Int(HashedRandom.first("\(seed):field") * Double(names.count))
        let index = (start + max(0, position)) % names.count
        return position < names.count ? names[index] : "\(names[index]) \(position / names.count + 1)"
    }

    public static func harvestDays(week: Int, day: Int, yield: (ProductionSeason) -> Double) -> Int {
        var ahead = 0
        while ahead < ProductionSeason.weeksPerYear && yield(ProductionSeason(week: week + ahead)) <= 0 { ahead += 1 }
        return max(1, ahead * 7 + 7 - day)
    }

    public static func weatherFactor(kind: String) -> Double {
        switch kind {
        case "sun", "mixed": return 1.02
        case "heat": return 0.92
        case "cold", "snow": return 0.95
        case "storm": return 0.85
        default: return 1
        }
    }

    public static func weather(_ s: GameState, countryCode: String, data: GameData) -> (kind: String, factor: Double) {
        let now = Weather.draw(country: countryCode, week: s.week, seed: s.seed, tables: data.balance.weather)
        return (now.kind, weatherFactor(kind: now.kind))
    }
}

public enum NightShift {
    static let key = "nsh"
    public static let machineHoursFactor = 1.5
    public static let premium = 0.25
    public static let extraWear = 0.25

    public static func lines(_ s: GameState) -> Set<Int> { Set((s.rest[key]?.array ?? []).map(\.int)) }

    public static func isOn(_ s: GameState, lineID: Int) -> Bool { lines(s).contains(lineID) }

    public static func set(_ s: inout GameState, lineID: Int, on: Bool) {
        var all = lines(s)
        if on { all.insert(lineID) } else { all.remove(lineID) }
        s.rest[key] = all.isEmpty ? nil : .array(all.sorted().map { .number(Double($0)) })
    }

    public static func pay(weeklyWages: Double, batches: Int, dayBatches: Int) -> Double {
        guard batches > dayBatches, batches > 0 else { return 0 }
        return weeklyWages * premium * Double(batches - dayBatches) / Double(batches)
    }
}

public enum ForwardSales {
    public static let weeksAhead = 3
    public static let shortFine = 0.1
    static let buyerFamilies = ["retail", "venue", "prod"]
    public static let contractWeeks = 2...12
    public static let contractPremium = 0.03

    public struct Order: Identifiable, Equatable, Sendable {
        public var id: Int
        public var buyer: String
        public var good: GoodID
        public var units: Double
        public var price: Double
        public var dueWeek: Int
        public var countryCode: String
    }

    public struct Offer: Equatable, Sendable {
        public var buyer: String
        public var good: GoodID
        public var units: Double
        public var price: Double
        public var dueWeek: Int
    }

    public static func orders(_ co: Company) -> [Order] {
        VolumeContracts.store(co)["fwd"].array.map {
            Order(id: $0["id"].int, buyer: $0["who"].string, good: GoodID(rawValue: $0["g"].string), units: $0["u"].double,
                  price: $0["p"].double, dueWeek: $0["w"].int, countryCode: $0["cc"].string)
        }
    }

    public static func promised(_ s: GameState, good: GoodID) -> Double {
        s.liveCompanies.reduce(0) { total, co in total + orders(co).filter { $0.good == good && $0.dueWeek <= s.week + weeksAhead }.reduce(0) { $0 + $1.units } }
    }

    public static func offer(_ s: GameState, companyID: Int, good: GoodID, weeklyOutput: Double, marketPrice: Double, data: GameData) -> Offer? {
        let units = weeklyOutput.rounded(.down)
        guard let co = s.company(companyID), co.status == .open, units >= 1, marketPrice > 0,
              !orders(co).contains(where: { $0.good == good }) else { return nil }
        var r = DeterministicRandom(seed: Int(HashedRandom.first("\(s.seed):fwd:\(s.week):\(companyID):\(good.rawValue)") * 1_000_000_000))
        let country = data.countries.resolve(co.countryCode, orHome: s.homeCountryCode)
        let family = buyerFamilies[Int(r.next() * Double(buyerFamilies.count)) % buyerFamilies.count]
        let buyer = CompanySetup.generateName(country: country, family: family, &r)
        let price = (marketPrice * r.range(0.95, 1.05) * 100).rounded() / 100
        return Offer(buyer: buyer, good: good, units: units, price: price, dueWeek: s.week + weeksAhead)
    }

    @discardableResult
    public static func agree(_ s: inout GameState, companyID: Int, offer: Offer, countryCode: String) -> Bool {
        guard let i = s.companyIndex(companyID), s.companies[i].status == .open,
              !orders(s.companies[i]).contains(where: { $0.good == offer.good }) else { return false }
        var sw = VolumeContracts.store(s.companies[i])
        var list = sw["fwd"].array
        list.append(.object(["id": .number(Double(s.makeID())), "who": .string(offer.buyer), "g": .string(offer.good.rawValue), "u": .number(offer.units),
                             "p": .number(offer.price), "w": .number(Double(offer.dueWeek)), "cc": .string(countryCode)]))
        sw["fwd"] = .array(list)
        VolumeContracts.addLog(&sw, week: s.week, "Sold ahead to \(offer.buyer).")
        s.companies[i].set(CompanyKey.salesWays, sw)
        return true
    }

    public static func contractBuyers(_ s: GameState, companyID: Int, good: GoodID, data: GameData) -> [String] {
        guard let co = s.company(companyID) else { return [] }
        let country = data.countries.resolve(co.countryCode, orHome: s.homeCountryCode)
        var r = DeterministicRandom(seed: Int(HashedRandom.first("\(s.seed):fwdc:\(s.week / 4):\(companyID):\(good.rawValue)") * 1_000_000_000))
        var names: [String] = []
        for family in buyerFamilies {
            let name = CompanySetup.generateName(country: country, family: family, &r)
            if !names.contains(name) { names.append(name) }
        }
        return names
    }

    public static func highestPrice(marketPrice: Double, weeks: Int) -> Double {
        let longer = Double(max(0, weeks - contractWeeks.lowerBound)) * 0.002
        return (marketPrice * (1 + contractPremium - longer) * 100).rounded(.down) / 100
    }

    @discardableResult
    public static func agreeContract(_ s: inout GameState, companyID: Int, buyer: String, good: GoodID, units: Double, price: Double, weeks: Int, countryCode: String) -> Bool {
        guard let i = s.companyIndex(companyID), s.companies[i].status == .open, contractWeeks.contains(weeks), units >= 1, price > 0,
              !orders(s.companies[i]).contains(where: { $0.good == good }) else { return false }
        var sw = VolumeContracts.store(s.companies[i])
        var list = sw["fwd"].array
        for week in 1...weeks {
            list.append(.object(["id": .number(Double(s.makeID())), "who": .string(buyer), "g": .string(good.rawValue), "u": .number(units),
                                 "p": .number(price), "w": .number(Double(s.week + week)), "cc": .string(countryCode)]))
        }
        sw["fwd"] = .array(list)
        VolumeContracts.addLog(&sw, week: s.week, "Supply contract with \(buyer) for \(weeks) weeks.")
        s.companies[i].set(CompanyKey.salesWays, sw)
        return true
    }

    public static func close(_ s: inout GameState, companyID: Int, orderID: Int) {
        guard let i = s.companyIndex(companyID) else { return }
        var sw = VolumeContracts.store(s.companies[i])
        sw["fwd"] = .array(sw["fwd"].array.filter { $0["id"].int != orderID })
        s.companies[i].set(CompanyKey.salesWays, sw)
    }
}
