import Foundation

public enum NameFilter {
    public static let reserved: [String] = ["admin", "moderator", "ledger", "support", "staff", "official"]
    public static let blocked: [String] = ["fuck", "shit", "cunt", "nazi", "bitch", "whore", "rape", "nigg", "fagg"]

    private static let digits: [Character: Character] = ["0": "o", "1": "i", "3": "e", "4": "a", "5": "s", "7": "t"]

    public static func squashed(_ raw: String) -> String {
        String(raw.lowercased().compactMap { (c: Character) -> Character? in
            if !c.isLetter && !c.isNumber { return nil }
            return digits[c] ?? c
        })
    }

    public static func isBlocked(_ raw: String) -> Bool {
        let flat = squashed(raw)
        return blocked.contains { flat.contains($0) }
    }

    public static func isReserved(_ raw: String) -> Bool {
        let flat = squashed(raw)
        return reserved.contains { flat.contains($0) }
    }

    public static func isWebAddress(_ raw: String) -> Bool {
        let flat = squashed(raw)
        return flat.contains("http") || flat.contains("www")
    }
}
