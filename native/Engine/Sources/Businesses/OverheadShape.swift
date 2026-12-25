import Foundation
import GameCore
import Finance

public enum OverheadShape {
    struct Shares { var power: Double; var variable: Double }

    static let table: [String: Shares] = {
        guard let url = Bundle.module.url(forResource: "overhead_shape", withExtension: "json", subdirectory: "Resources"),
              let raw = try? Data(contentsOf: url), let json = try? JSONDecoder().decode(JSONValue.self, from: raw) else { return [:] }
        return json["trades"].object.mapValues { Shares(power: $0["power"].double, variable: $0["variable"].double) }
    }()

    public static var tradeIDs: [String] { table.keys.sorted() }

    public static func powerShare(_ tradeID: String) -> Double { table[tradeID]?.power ?? 0 }

    public struct Line: Equatable, Sendable {
        public var good: GoodID
        public var share: Double
    }

    static let serviceBook: JSONValue = {
        guard let url = Bundle.module.url(forResource: "overhead_shape", withExtension: "json", subdirectory: "Resources"),
              let raw = try? Data(contentsOf: url), let json = try? JSONDecoder().decode(JSONValue.self, from: raw) else { return .null }
        return json["services"]
    }()

    public static let powerGood = GoodID(rawValue: "power")

    public static func serviceLines(_ tradeID: String) -> [Line] {
        let book = serviceBook
        let sells = book["sells"].object
        func ownGood(_ good: String) -> Bool { sells[good]?.string == tradeID }
        var lines = book["default"].object.sorted { $0.key < $1.key }.filter { !ownGood($0.key) }.map { Line(good: GoodID(rawValue: $0.key), share: $0.value.double) }
        for (good, entry) in book["extra"].object.sorted(by: { $0.key < $1.key }) where !ownGood(good) && entry["trades"].array.contains(where: { $0.string == tradeID }) {
            lines.append(Line(good: GoodID(rawValue: good), share: entry["share"].double))
        }
        return lines
    }

    public static func lines(_ tradeID: String) -> [Line] {
        let power = powerShare(tradeID)
        var all = serviceLines(tradeID)
        if power > 0, sellsNotPower(tradeID) { all.append(Line(good: powerGood, share: power)) }
        return all
    }

    static func sellsNotPower(_ tradeID: String) -> Bool { serviceBook["sells"]["power"].string != tradeID }

    static func variableShare(_ tradeID: String) -> Double { table[tradeID]?.variable ?? 0 }

    public static func flatShare(_ tradeID: String) -> Double {
        let service = serviceLines(tradeID).reduce(0) { $0 + $1.share }
        return max(0, 1 - powerShare(tradeID) - variableShare(tradeID) - service)
    }

    static func activity(util: Double) -> Double {
        min(1.2, max(0.85, 1 + 0.3 * (util / 0.6 - 1)))
    }

    public static func powerActivity(util: Double) -> Double { activity(util: util) }

    static func settle(_ s: inout GameState, _ i: Int, _ bd: Trade, base: Double, util: Double, _ w: World) -> Double {
        let shares = table[bd.id] ?? Shares(power: 0, variable: 0)
        let busy = activity(util: util)
        let bought = lines(bd.id)
        let boughtPower = bought.contains { $0.good == powerGood }
        let area = s.companies[i].value(CompanyKey.areaPower)
        let saving = PremisesLooks.powerFactor(s, businessID: s.companies[i].id) * (area.isNull ? 1 : area.double)
        var total = base * flatShare(bd.id) + base * shares.variable * busy
        if !boughtPower { total += base * shares.power * busy * saving * EnergyMarket.costFactor(s) }
        var goodsCost = 0.0
        var parts: [(name: String, amount: Double)] = []
        if !boughtPower { parts.append(("Electricity", base * shares.power * busy * saving * EnergyMarket.costFactor(s))) }
        parts.append(("Day-to-day running", base * flatShare(bd.id) + base * shares.variable * busy))
        var helpPaid = 0.0
        for line in lines(bd.id) {
            let activityFactor = line.good == powerGood ? busy * saving : 1
            let value = base * line.share * activityFactor
            let used = GoodsFlow.consumeLine(&s, companyIndex: i, good: line.good, valueAtReference: value, priceFactor: line.good == powerGood ? EnergyMarket.costFactor(s) : 1, w)
            total += used.open
            goodsCost += used.stock
            parts.append((line.good == powerGood ? "Electricity" : GoodsUse.catalogue?.good(line.good)?.name ?? "Bought-in services", used.open + used.stock))
            helpPaid += used.paid
        }
        let id = s.companies[i].id
        let before = s.transient.dayCosts[id]
        if total > 0 { Payments.companyPays(&s, companyID: id, amount: total, category: "oth") }
        if goodsCost > 0 {
            s.companies[i].inventory = max(0, s.companies[i].inventory - goodsCost)
            s.books.add("oth", goodsCost)
            var b = s.companies[i].activity; b.add("oth", goodsCost); s.companies[i].activity = b
        }
        let booked = (total > 0 ? jsRound(total) : 0) + (goodsCost > 0 ? goodsCost : 0)
        let weight = parts.reduce(0) { $0 + $1.amount }
        if weight > 0 {
            s.transient.dayCosts[id] = before
            for part in parts { s.noteDayCost(companyID: id, book: "oth", name: part.name, amount: booked * part.amount / weight) }
        }
        return total + goodsCost + helpPaid
    }
}
