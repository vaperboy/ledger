import Foundation
import GameCore

public enum GroupNaming {
    public static let minLength = 2
    public static let maxLength = 24
    static let key = "grpName"
    static let suffix = " Group"
    static let fallback = "My Group"
    private static let punctuation: Set<Character> = [" ", "'", "\u{2019}", "-", "&", ".", "_"]

    public static func clean(_ raw: String) -> String {
        raw.split(whereSeparator: { (c: Character) -> Bool in c.isWhitespace }).joined(separator: " ")
    }

    public static func problem(with raw: String) -> String? {
        let name = clean(raw)
        if name.count < minLength { return "Use at least \(minLength) characters." }
        if name.count > maxLength { return "Use at most \(maxLength) characters." }
        if !name.allSatisfy({ $0.isLetter || $0.isNumber || punctuation.contains($0) }) { return "Use letters, numbers and simple punctuation only." }
        if let first = name.first, !(first.isLetter || first.isNumber) { return "Start with a letter or a number." }
        if NameFilter.isBlocked(name) { return "That name is not allowed." }
        if NameFilter.isReserved(name) { return "That name is reserved." }
        if NameFilter.isWebAddress(name) { return "A name cannot be a web address." }
        return nil
    }

    public static func defaultName(playerName: String) -> String {
        guard let last = clean(playerName).split(separator: " ").last else { return fallback }
        let name = String(last.prefix(maxLength - suffix.count)) + suffix
        return problem(with: name) == nil ? name : fallback
    }
}

public extension GameEngine {
    private var ownGroupName: String { state.player.raw[GroupNaming.key]?.string ?? "" }

    var hasOwnGroupName: Bool { !ownGroupName.isEmpty }

    var groupName: String { hasOwnGroupName ? ownGroupName : GroupNaming.defaultName(playerName: state.player.name) }

    @discardableResult
    mutating func setGroupName(_ raw: String) -> SettingResult {
        let name = GroupNaming.clean(raw)
        return applySetting(refuse: { (_: GameState) -> String? in name.isEmpty ? nil : GroupNaming.problem(with: name) },
                            probe: { (s: GameState) -> JSONValue in s.player.raw[GroupNaming.key] ?? .null }) { s, _, _ in
            s.player.raw[GroupNaming.key] = name.isEmpty ? nil : .string(name)
        }
    }
}
