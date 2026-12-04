import Foundation
import GameCore

public enum ProgressionMigration {
    public static let goalOutfitsKey = "gout"

    static let retiredKeys: [String] = ["dy59", "playStreak", "pcnt"]
    static let counterMetrics: Set<String> = ["advance", "weeks", "decision", "event", "answered"]
    static let careerOutfits: [String: String] = [
        "k3": "outfit.goal.regulars", "k5": "outfit.goal.coinvest", "k7": "outfit.goal.laurelcoat", "k10": "outfit.goal.trophyblazer",
        "k12": "outfit.goal.bannercardigan", "k14": "outfit.goal.diamondjacket", "k16": "outfit.goal.crowncollar", "k18": "outfit.goal.skylinesuit",
        "k20": "outfit.goal.crestblazer", "k21": "outfit.goal.bellsleeve", "k24": "outfit.goal.sealedlapel"]

    static func monthlyMissionXP(_ e: JSONValue) -> Int { 10 + Int((Double(max(1, e["mn"].int)) * 1.2).rounded()) }

    static func isDone(_ e: JSONValue) -> Bool { e["n"].double > 0 && e["x"].double >= e["n"].double }

    static func counts(_ e: JSONValue) -> Bool { !counterMetrics.contains(String(e["rk"].string.split(separator: "|").first ?? "")) }

    public static func retiredProgressionMigrated(_ state: [String: JSONValue]) -> [String: JSONValue] {
        var s = state
        for key in retiredKeys { s[key] = nil }
        moveCareerOutfits(&s)
        payMonthlyMissions(&s)
        dropCounterMissions(&s)
        dropProfitStreak(&s)
        dropAdvancedGoals(&s)
        return s
    }

    static func moveCareerOutfits(_ s: inout [String: JSONValue]) {
        guard let car = s["car"] else { return }
        var outfits: [String] = (s[goalOutfitsKey] ?? .null).array.map { (v: JSONValue) -> String in v.string }
        let earned: [String] = car["cos"].array.map { (v: JSONValue) -> String in v.string }
        let unclaimed: [String] = car["done"].object.filter { (e: (key: String, value: JSONValue)) -> Bool in e.value["u"].int != 0 }
            .keys.sorted().compactMap { (id: String) -> String? in careerOutfits[id] }
        for id in earned + unclaimed where !outfits.contains(id) { outfits.append(id) }
        s[goalOutfitsKey] = outfits.isEmpty ? nil : .array(outfits.map { (id: String) -> JSONValue in .string(id) })
        s["car"] = nil
    }

    static func payMonthlyMissions(_ s: inout [String: JSONValue]) {
        guard var root = s["msn"], !root["s"].isNull else { return }
        let month: JSONValue = root["s"]
        let owed: Int = (month["l"].array + month["k"].array).filter { (e: JSONValue) -> Bool in isDone(e) && e["c"].int == 0 }
            .reduce(0) { (n: Int, e: JSONValue) -> Int in n + monthlyMissionXP(e) }
        if owed > 0 {
            var lvl: JSONValue = s["lvl"] ?? .object([:])
            lvl["xp"] = .number(Double(max(0, lvl["xp"].int) + owed))
            s["lvl"] = lvl
        }
        var kept: [String: JSONValue] = root.object
        kept["s"] = nil
        root = .object(kept)
        s["msn"] = root
    }

    static func dropCounterMissions(_ s: inout [String: JSONValue]) {
        guard var root = s["msn"] else { return }
        for period in ["d", "w"] where !root[period].isNull {
            var set: JSONValue = root[period]
            set["l"] = .array(set["l"].array.filter { (e: JSONValue) -> Bool in counts(e) || isDone(e) })
            root[period] = set
        }
        if root != s["msn"] { s["msn"] = root }
    }

    static func dropProfitStreak(_ s: inout [String: JSONValue]) {
        guard let miles = s["miles"], !(miles["s"].isNull && miles["bs"].isNull) else { return }
        var kept: [String: JSONValue] = miles.object
        kept["s"] = nil
        kept["bs"] = nil
        s["miles"] = .object(kept)
    }

    static func dropAdvancedGoals(_ s: inout [String: JSONValue]) {
        guard let ladder = s["ldr"], !ladder["adv"].isNull else { return }
        var kept: [String: JSONValue] = ladder.object
        kept["adv"] = nil
        s["ldr"] = .object(kept)
    }
}
