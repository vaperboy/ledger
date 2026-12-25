import Foundation
import GameCore
import Countries
import Businesses

public enum DayDropKind: String, CaseIterable, Sendable {
    case nothing, gold, box, offer
}

public enum DayVisitKind: String, CaseIterable, Sendable {
    case bigClient, influencer, press

    public var title: String {
        switch self {
        case .bigClient: return "Big client visit"
        case .influencer: return "Influencer visit"
        case .press: return "Press story"
        }
    }

    var mods: DayMods {
        switch self {
        case .bigClient: return DayMods(arrivals: 0.35, minArrivals: 4, roomFactor: 1.3, shelfAdd: 4)
        case .influencer: return DayMods(arrivals: 0.9, minArrivals: 8, roomFactor: 1.6, shelfAdd: 8)
        case .press: return DayMods(arrivals: 0.5, roomFactor: 1.3, shelfAdd: 4)
        }
    }
}

public struct DayVisit: Equatable, Sendable {
    public var kind: DayVisitKind
    public var companyID: Int
    public var company: String
    public var customers: Int
    public var money: Double
    public var line: String

    public init(kind: DayVisitKind, companyID: Int, company: String, customers: Int, money: Double, line: String) {
        self.kind = kind
        self.companyID = companyID
        self.company = company
        self.customers = customers
        self.money = money
        self.line = line
    }
}

public struct DayOffer: Equatable, Sendable {
    public enum Kind: String, CaseIterable, Sendable { case bulkOrder, cheapLease, pressStory }

    public var kind: Kind
    public var companyID: Int
    public var title: String
    public var detail: String
    public var revenue: Double
    public var cost: Double
    public var fee: Double
    public var saving: Double
    public var itemID: String
    public var product: String
    public var quantity: Int
    public var unitPrice: Double
    public var until: Int

    public init(kind: Kind, companyID: Int, title: String, detail: String, revenue: Double = 0, cost: Double = 0, fee: Double = 0, saving: Double = 0,
                itemID: String = "", product: String = "", quantity: Int = 0, unitPrice: Double = 0, until: Int = 0) {
        self.until = until
        self.itemID = itemID
        self.product = product
        self.quantity = quantity
        self.unitPrice = unitPrice
        self.kind = kind
        self.companyID = companyID
        self.title = title
        self.detail = detail
        self.revenue = revenue
        self.cost = cost
        self.fee = fee
        self.saving = saving
    }

    public func acceptWords(_ cur: Currency) -> String {
        kind == .bulkOrder ? "Take the order" : "Pay " + cur.amount(fee)
    }

    public static func endWords(daysLeft: Int) -> String {
        daysLeft > 1 ? "Open for \(daysLeft) days, this one included" : "Last day: it ends when you press Next day"
    }

    public var gain: Double {
        switch kind {
        case .bulkOrder: return revenue - cost
        case .cheapLease: return saving - fee
        case .pressStory: return -fee
        }
    }
}

public enum DayDrop: Equatable, Sendable {
    case box(BoxKind)
    case gold(Int, jackpot: Bool)
    case customer(DayVisit)
    case offer(DayOffer)
}

public enum DayDrops {
    public static let visitChance = 0.06
    public static let jackpotChance = 0.02
    public static let jackpotGold = 120
    public static let smallGold: ClosedRange<Int> = 2...8
    public static let bands: [Double] = [0.34, 0.67, 0.9]
    static let heldKey = "ddropHeld"

    public static func rewardsPaid(_ s: GameState) -> Bool { s.rest[heldKey] == nil }

    public static func setRewardsPaid(_ s: inout GameState, _ paid: Bool) { s.rest[heldKey] = paid ? nil : .bool(true) }

    static let boxRows: [[(kind: BoxKind, weight: Double)]] = [
        [(.free, 90), (.cabinet, 10)],
        [(.free, 60), (.cabinet, 35), (.grand, 5)],
        [(.free, 35), (.cabinet, 45), (.grand, 17), (.elite, 3)],
        [(.free, 15), (.cabinet, 45), (.grand, 32), (.elite, 8)],
    ]

    static func band(_ quality: Double) -> Int {
        bands.filter { (b: Double) -> Bool in quality >= b }.count
    }

    public static func rarity(_ kind: BoxKind) -> BoxRarity {
        switch kind {
        case .cabinet: return .rare
        case .grand: return .epic
        case .elite: return .legendary
        default: return .common
        }
    }

    public static func clamped(_ quality: Double) -> Double { min(1, max(0, quality)) }

    public static func odds(quality: Double) -> [(kind: DayDropKind, probability: Double)] {
        let q: Double = clamped(quality)
        let weights: [(DayDropKind, Double)] = [(.nothing, 34 - 24 * q), (.gold, 30), (.box, 20 + 20 * q), (.offer, 10 + 4 * q)]
        let total: Double = weights.reduce(0) { (a: Double, w: (DayDropKind, Double)) -> Double in a + w.1 }
        return weights.map { (w: (DayDropKind, Double)) -> (kind: DayDropKind, probability: Double) in (w.0, w.1 / total) }
    }

    public static func boxOdds(quality: Double) -> [(kind: BoxKind, probability: Double)] {
        let row: [(kind: BoxKind, weight: Double)] = boxRows[band(clamped(quality))]
        let total: Double = row.reduce(0) { (a: Double, r: (kind: BoxKind, weight: Double)) -> Double in a + r.weight }
        return row.map { (r: (kind: BoxKind, weight: Double)) -> (kind: BoxKind, probability: Double) in (r.kind, r.weight / total) }
    }

    static func pick<T>(_ rows: [(T, Double)], _ roll: Double) -> T {
        var left: Double = roll
        for r in rows {
            left -= r.1
            if left <= 0 { return r.0 }
        }
        return rows[rows.count - 1].0
    }

    public static func rollKind(quality: Double, _ r: inout HashedRandom) -> DayDropKind {
        pick(odds(quality: quality).map { (o: (kind: DayDropKind, probability: Double)) -> (DayDropKind, Double) in (o.kind, o.probability) }, r.next())
    }

    public static func rollBox(quality: Double, _ r: inout HashedRandom) -> BoxKind {
        pick(boxOdds(quality: quality).map { (o: (kind: BoxKind, probability: Double)) -> (BoxKind, Double) in (o.kind, o.probability) }, r.next())
    }

    public static func rollGold(_ r: inout HashedRandom) -> (amount: Int, jackpot: Bool) {
        if r.next() < jackpotChance { return (jackpotGold, true) }
        let span: Int = smallGold.upperBound - smallGold.lowerBound + 1
        return (smallGold.lowerBound + min(span - 1, Int(r.next() * Double(span))), false)
    }

    public static func rollVisit(_ r: inout HashedRandom) -> DayVisitKind? {
        guard r.next() < visitChance else { return nil }
        return r.next() < 0.6 ? .bigClient : .influencer
    }
}
