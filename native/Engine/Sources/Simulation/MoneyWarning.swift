import Foundation
import GameCore
import Finance

enum MoneyWarning {
    static let raisedKey = "troubleW"
    static let seenKey = "troubleSeen"

    static func raisedWeek(_ s: GameState) -> Int? {
        guard let w = s.rest[StateKey.flags]?[raisedKey], !w.isNull else { return nil }
        return w.int
    }

    static func unseen(_ s: GameState) -> Bool {
        guard let raised = raisedWeek(s) else { return false }
        let seen = s.rest[StateKey.flags]?[seenKey]
        return seen == nil || seen!.isNull || seen!.int != raised
    }

    static func raise(_ s: inout GameState) { set(&s, raisedKey, .number(Double(s.week))) }

    static func clear(_ s: inout GameState) {
        guard raisedWeek(s) != nil else { return }
        set(&s, raisedKey, .null)
        set(&s, seenKey, .null)
    }

    static func markSeen(_ s: inout GameState) {
        guard let raised = raisedWeek(s) else { return }
        set(&s, seenKey, .number(Double(raised)))
    }

    private static func set(_ s: inout GameState, _ key: String, _ value: JSONValue) {
        var flags = s.rest[StateKey.flags] ?? .object([:])
        flags[key] = value
        s.rest[StateKey.flags] = flags
    }
}
