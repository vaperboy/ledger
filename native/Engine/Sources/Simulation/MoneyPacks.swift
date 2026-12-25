import Foundation
import GameCore
import Countries
import Finance

public struct MoneyPack: Equatable, Sendable, Identifiable {
    public var id: String
    public var name: String
    public var gold: Int
    public var bonusPercent: Int
    public var isFree: Bool = false
}

public enum MoneyPacks {
    public static let label = "Money bought with gold"
    public static let freeLabel = "Free money pack"
    static let rememberLimit = 200

    public static let packs: [MoneyPack] = GoldPrices.table["gold"]["moneyPacks"].array.map { (e: JSONValue) -> MoneyPack in
        MoneyPack(id: e["id"].string, name: e["name"].string, gold: e["gold"].int, bonusPercent: e["bonusPercent"].int)
    }

    private static let freeEntry: JSONValue = GoldPrices.table["gold"]["freeMoneyPack"]

    public static let free: MoneyPack = MoneyPack(id: freeEntry["id"].string, name: freeEntry["name"].string, gold: freeEntry["gold"].int, bonusPercent: 0, isFree: true)

    public static var freePerDay: Int { freeEntry["perDay"].int }

    public static var weeklyGoldCap: Int { GoldPrices.table["gold"]["moneyPackWeeklyGold"].int }

    public static func weeklyRoom(used: Int) -> Int { max(0, weeklyGoldCap - max(0, used)) }

    public static func fitsThisWeek(_ pack: MoneyPack, used: Int) -> Bool { pack.isFree || price(pack) <= weeklyRoom(used: used) }

    public static func pack(_ id: String) -> MoneyPack? {
        id == free.id ? free : packs.first { (p: MoneyPack) -> Bool in p.id == id }
    }

    public static func price(_ pack: MoneyPack) -> Int { pack.isFree ? 0 : pack.gold }

    public static func gameMoney(_ pack: MoneyPack) -> Double {
        jsRound(GoldValue.gameMoney(gold: Double(pack.gold)) * Double(100 + pack.bonusPercent) / 100)
    }

    public static func local(_ pack: MoneyPack, currency: Currency) -> Double { gameMoney(pack) / currency.rate }

    public static func bought(_ s: GameState) -> Double { s.rest["mpkBought"]?.double ?? 0 }

    @discardableResult
    public static func claim(_ s: inout GameState, pack: MoneyPack, claimID: String) -> Double? {
        guard !claimID.isEmpty else { return nil }
        var seen: [JSONValue] = (s.rest["mpk"] ?? .null).array
        if seen.contains(where: { $0.string == claimID }) { return nil }
        let cash: Double = gameMoney(pack)
        guard cash > 0 else { return nil }
        seen.append(.string(claimID))
        s.rest["mpk"] = .array(seen)
        if !pack.isFree { s.rest["mpkBought"] = .number(bought(s) + cash) }
        Ledger.move(&s, cash, why: pack.isFree ? freeLabel : label)
        return cash
    }
}

public extension GameEngine {
    @discardableResult
    mutating func claimMoneyPack(_ packID: String, claimID: String) -> Double? {
        guard let pack = MoneyPacks.pack(packID) else { return nil }
        var paid: Double?
        update { s, _, _ in paid = MoneyPacks.claim(&s, pack: pack, claimID: claimID) }
        return paid
    }
}
