import Foundation
import GameCore

public enum MissionCounters {
    static let storeKey = "pcnt"

    public static func note(_ s: inout GameState, _ metric: String, _ amount: Int = 1) {
        guard amount > 0 else { return }
        var o: [String: JSONValue] = (s.rest[storeKey] ?? .null).object
        o[metric] = .number(Double((o[metric]?.int ?? 0) + amount))
        s.rest[storeKey] = .object(o)
    }

    public static func counters(_ s: GameState) -> [String: Int] {
        (s.rest[storeKey] ?? .null).object.mapValues { (v: JSONValue) -> Int in v.int }
    }

    public static func noteAnswer(_ s: inout GameState, decision: Bool) {
        note(&s, decision ? "decision" : "event")
        note(&s, "answered")
    }
}
