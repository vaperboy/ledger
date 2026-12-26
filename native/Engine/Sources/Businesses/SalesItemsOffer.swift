import Foundation
import GameCore

public struct SalesItemChoice: Equatable, Identifiable, Sendable {
    public var id: String
    public var name: String
    public var isService: Bool
    public var isOffered: Bool
    public var reason: String? = nil
}

extension SalesItems {
    static func startNothingOffered(_ co: inout Company, _ bd: Trade) {
        co.set(key, .array(defaults(co, bd).map(encode)))
        co.set(pickKey, .object(["only": .bool(true), "keep": .array([]), "hide": .array([])]))
    }

    public static func startBare(_ s: inout GameState, companyID: Int) {
        guard let i = s.companyIndex(companyID) else { return }
        let co = s.companies[i]
        guard !FarmFactory.handles(co.type), co.type != "club" else { return }
        var pick = co.value(pickKey).object
        guard pick["only"]?.bool == true else { return }
        pick["bare"] = .bool(true)
        pick["keep"] = .array([])
        s.companies[i].set(pickKey, .object(pick))
    }

    public static func isBare(_ co: Company) -> Bool { co.value(pickKey)["bare"].bool }

    static func isStarterPlaceholder(_ co: Company) -> Bool {
        let ids = co.value(key).array.map { $0["id"].string }
        return !ids.isEmpty && ids.allSatisfy { $0.count > 1 && $0.hasPrefix("d") && $0.dropFirst().allSatisfy(\.isNumber) }
    }

    public static func offerEverything(_ s: inout GameState, companyIndex i: Int, _ bd: Trade) {
        guard s.companies[i].value(pickKey)["only"].bool else { return }
        s.companies[i].set(pickKey, .object(["only": .bool(false), "keep": .array([]), "hide": .array([])]))
    }

    public static func choices(_ co: Company, _ bd: Trade) -> [SalesItemChoice] {
        let hidden = hiddenIDs(co)
        return stored(co, bd).map { SalesItemChoice(id: $0.id, name: $0.name, isService: $0.isService, isOffered: !hidden.contains($0.id)) }
    }

    public static func setOffered(_ s: inout GameState, companyID: Int, itemID: String, on: Bool) {
        guard let i = s.companyIndex(companyID) else { return }
        var pick: [String: JSONValue] = s.companies[i].value(pickKey).object
        var keep: [JSONValue] = (pick["keep"]?.array ?? []).filter { $0.string != itemID }
        var hide: [JSONValue] = (pick["hide"]?.array ?? []).filter { $0.string != itemID }
        if on { keep.append(.string(itemID)) } else { hide.append(.string(itemID)) }
        pick["only"] = .bool(pick["only"]?.bool ?? false)
        pick["keep"] = .array(keep)
        pick["hide"] = .array(hide)
        s.companies[i].set(pickKey, .object(pick))
    }
}
