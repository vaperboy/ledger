import Foundation
import GameCore

enum ProfileRules {
    static let minLength = 3, maxLength = 16

    static func problem(with raw: String) -> String? {
        let name: String = clean(raw)
        if name.count < minLength { return "Use at least \(minLength) characters." }
        if name.count > maxLength { return "Use at most \(maxLength) characters." }
        if !name.unicodeScalars.allSatisfy({ isAllowed($0) }) { return "Use letters, numbers and _ only, with no spaces." }
        if let first = name.unicodeScalars.first, !isLetter(first) { return "Start with a letter." }
        if NameFilter.isBlocked(name) { return "That name is not allowed." }
        if NameFilter.isReserved(name) { return "That name is reserved." }
        if NameFilter.isWebAddress(name) { return "A name cannot be a web address." }
        return nil
    }

    static func clean(_ raw: String) -> String { raw.trimmingCharacters(in: .whitespacesAndNewlines) }

    static func isOwnName(_ name: String, profile: PlayerProfile?) -> Bool {
        let key: String = clean(name).lowercased()
        guard !key.isEmpty, let p = profile else { return false }
        return clean(p.displayName).lowercased() == key
    }

    static func showsTaken(_ result: UsernameResult?, name: String, profile: PlayerProfile?, chosen: Bool, checked: Bool = true) -> Bool {
        checked && chosen && result == .taken && !isOwnName(name, profile: profile)
    }

    private static func isLetter(_ s: Unicode.Scalar) -> Bool { (s.value >= 65 && s.value <= 90) || (s.value >= 97 && s.value <= 122) }

    private static func isAllowed(_ s: Unicode.Scalar) -> Bool { isLetter(s) || (s.value >= 48 && s.value <= 57) || s == "_" }
}
