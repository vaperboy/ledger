import Foundation

public struct MarketSearchEntry: Equatable, Sendable {
    public var name: String
    public var seller: String
    public var category: String
    public var kind: String

    public init(name: String, seller: String, category: String, kind: String) {
        self.name = name
        self.seller = seller
        self.category = category
        self.kind = kind
    }
}

public enum MarketSearch {
    private static let letters: [(from: String, to: String)] = [
        ("\u{00F8}", "o"), ("\u{00E6}", "ae"), ("\u{0153}", "oe"), ("\u{00DF}", "ss"), ("\u{0142}", "l"), ("\u{0111}", "d"), ("\u{00F0}", "d"), ("\u{00FE}", "th"),
    ]

    public static func normalise(_ text: String) -> String {
        var folded = text.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil).lowercased()
        for letter in letters { folded = folded.replacingOccurrences(of: letter.from, with: letter.to) }
        return folded
    }

    public static func words(_ query: String) -> [String] {
        normalise(query).split(whereSeparator: { $0.isWhitespace || $0 == "," }).map(String.init)
    }

    public static func matches(_ entry: MarketSearchEntry, query: String, category: String? = nil) -> Bool {
        if let category, entry.category != category { return false }
        let wanted = words(query)
        guard !wanted.isEmpty else { return true }
        let haystack = [entry.name, entry.seller, entry.category, entry.kind].map(normalise).joined(separator: " ")
        return wanted.allSatisfy { haystack.contains($0) }
    }

    public static func filter<Item>(_ items: [Item], query: String, category: String? = nil, entry: (Item) -> MarketSearchEntry) -> [Item] {
        items.filter { matches(entry($0), query: query, category: category) }
    }
}
