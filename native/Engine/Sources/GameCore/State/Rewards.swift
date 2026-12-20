import Foundation

public enum RewardSource: String, Sendable, CaseIterable {
    case ladder, mission, firstStep, day, week, trophy

    var remembersEveryKey: Bool { self != .day && self != .week }
}

public struct RewardGrant: Equatable, Sendable {
    public var xp: Int
    public var gold: Int
    public init(xp: Int, gold: Int) { self.xp = xp; self.gold = gold }
}

public enum RewardLedger {
    static let storeKey = "paid"
    static let recentKeysKept = 2

    public static func isPaid(_ s: GameState, source: RewardSource, key: String) -> Bool {
        (s.rest[storeKey]?[source.rawValue].array ?? []).contains { $0.string == key }
    }

    public static func claim(_ s: inout GameState, source: RewardSource, key: String) -> Bool {
        guard !isPaid(s, source: source, key: key) else { return false }
        var root: JSONValue = s.rest[storeKey] ?? .object([:])
        var keys: [JSONValue] = root[source.rawValue].array
        keys.append(.string(key))
        if !source.remembersEveryKey, keys.count > recentKeysKept { keys.removeFirst(keys.count - recentKeysKept) }
        root[source.rawValue] = .array(keys)
        s.rest[storeKey] = root
        return true
    }
}
