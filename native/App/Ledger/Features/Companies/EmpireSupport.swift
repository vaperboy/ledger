import Foundation

enum EmpireSeenStore {
    static func lastSeen(_ key: String) -> Int {
        UserDefaults.standard.object(forKey: "empire.seen." + key) as? Int ?? -1
    }

    static func markSeen(_ key: String, _ week: Int) {
        UserDefaults.standard.set(week, forKey: "empire.seen." + key)
    }
}

enum EmpireBuyerGlyph {
    static let icon: MBIcon = .group

    static func isFund(_ name: String) -> Bool {
        ["Fund", "Capital", "Partners", "Holdings", "Ventures"].contains { name.contains($0) }
    }
}
