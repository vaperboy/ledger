import Foundation
import GameCore

public struct ShareEvent: Equatable, Sendable, Identifiable {
    public enum Kind: String, Equatable, Sendable { case invited, newShares, youSold, holderSold, boughtBack, companySold }

    public var id: Int
    public var week: Int
    public var day: Int
    public var kind: Kind
    public var name: String
    public var from: String
    public var percent: Double
    public var amount: Double
}

public enum ShareLog {
    public static let kept = 24

    public static func events(_ co: Company) -> [ShareEvent] {
        co.value(CompanyKey.shareLog).array.enumerated().compactMap { (n: Int, v: JSONValue) -> ShareEvent? in
            guard let kind = ShareEvent.Kind(rawValue: v["k"].string) else { return nil }
            return ShareEvent(id: n, week: v["w"].int, day: v["d"].int, kind: kind, name: v["n"].string, from: v["f"].string, percent: v["p"].double, amount: v["a"].double)
        }.reversed()
    }

    public static func add(_ s: inout GameState, _ i: Int, _ kind: ShareEvent.Kind, name: String, from: String = "", percent: Double, amount: Double) {
        var list = s.companies[i].value(CompanyKey.shareLog).array
        var percent = percent, amount = amount
        if let last = list.last, last["k"].string == kind.rawValue, last["n"].string == name, last["f"].string == from, last["w"].int == s.week, kind != .invited {
            percent += last["p"].double
            amount += last["a"].double
            list.removeLast()
        }
        list.append(.object(["w": .number(Double(s.week)), "d": .number(Double(s.day)), "k": .string(kind.rawValue), "n": .string(name), "f": .string(from),
                             "p": .number(percent), "a": .number(amount)]))
        s.companies[i].set(CompanyKey.shareLog, .array(Array(list.suffix(kept))))
    }

    static func add(_ s: inout GameState, _ i: Int, _ kind: ShareEvent.Kind, name: String, from: String = "", shares: Int, of total: Int, amount: Double) {
        add(&s, i, kind, name: name, from: from, percent: Double(shares) / Double(max(1, total)) * 100, amount: amount)
    }
}
