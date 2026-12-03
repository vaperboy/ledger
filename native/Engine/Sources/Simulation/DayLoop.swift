import Foundation
import GameCore
import Finance
import Businesses

public struct DayEffect: Equatable, Sendable {
    public var title: String
    public var line: String
    public var customers: Int
    public var good: Bool

    public init(title: String, line: String, customers: Int, good: Bool) {
        self.title = title
        self.line = line
        self.customers = customers
        self.good = good
    }
}

public struct DayEventOffer: Equatable, Sendable {
    public var title: String
    public var line: String
    public var takeLabel: String
    public var skipLabel: String

    public init(title: String, line: String, takeLabel: String, skipLabel: String) {
        self.title = title
        self.line = line
        self.takeLabel = takeLabel
        self.skipLabel = skipLabel
    }
}

public struct DayDrop: Equatable, Sendable, Identifiable {
    public enum Kind: Equatable, Sendable {
        case box(BoxRarity)
        case rareCustomer(name: String, line: String, amount: Double)
        case gold(Int)
        case event(DayEventOffer)
    }

    public var id: String
    public var kind: Kind

    public init(id: String, kind: Kind) {
        self.id = id
        self.kind = kind
    }
}

public extension GameEngine {
    static let dayLoopKey = "dayLoop"

    var dayEffects: [DayEffect] {
        (state.rest[Self.dayLoopKey]?["fx"].array ?? []).map { (v: JSONValue) -> DayEffect in
            DayEffect(title: v["t"].string, line: v["l"].string, customers: v["c"].int, good: v["g"].bool)
        }
    }

    var dayDrops: [DayDrop] {
        (state.rest[Self.dayLoopKey]?["drops"].array ?? []).compactMap { (v: JSONValue) -> DayDrop? in
            let id: String = v["id"].string
            switch v["k"].string {
            case "box": return DayDrop(id: id, kind: .box(BoxRarity(rawValue: v["r"].string) ?? .common))
            case "rare": return DayDrop(id: id, kind: .rareCustomer(name: v["n"].string, line: v["l"].string, amount: v["a"].double))
            case "gold": return DayDrop(id: id, kind: .gold(v["a"].int))
            case "event": return DayDrop(id: id, kind: .event(DayEventOffer(title: v["t"].string, line: v["l"].string, takeLabel: v["y"].string, skipLabel: v["s"].string)))
            default: return nil
            }
        }
    }

    var pendingDecision: Message? {
        blockingMessage ?? popupDecisions.first
    }

    @discardableResult
    mutating func settleDayEvent(id: String, take: Bool) -> Bool {
        guard var loop = state.rest[Self.dayLoopKey] else { return false }
        let drops: [JSONValue] = loop["drops"].array
        guard drops.contains(where: { (v: JSONValue) -> Bool in v["id"].string == id }) else { return false }
        loop["drops"] = .array(drops.filter { (v: JSONValue) -> Bool in v["id"].string != id })
        let next: JSONValue = loop
        update { (s: inout GameState, _: GameData, _: FinanceContext) -> Void in s.rest[Self.dayLoopKey] = next }
        return true
    }
}
