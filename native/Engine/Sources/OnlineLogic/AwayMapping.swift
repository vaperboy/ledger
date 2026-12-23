import Foundation

public enum AwayKind: String, Equatable, Sendable { case auction, sale, offer, decision, gift, message, market, friend }

public enum AwayDestination: String, Equatable, Sendable { case bank, marketplace, auctions, shares, friends, inbox }

public struct AwayEntry: Equatable, Sendable, Identifiable {
    public var id: String
    public var kind: AwayKind
    public var text: String
    public var amount: Double?
    public var currency: String?
    public var needsYou: Bool
    public var destination: AwayDestination?
    public var at: Double?

    public init(id: String, kind: AwayKind, text: String, amount: Double? = nil, currency: String? = nil,
                needsYou: Bool = false, destination: AwayDestination? = nil, at: Double? = nil) {
        self.id = id; self.kind = kind; self.text = text; self.amount = amount; self.currency = currency
        self.needsYou = needsYou; self.destination = destination; self.at = at
    }
}

public enum AwayMapping {
    public static func settlement(id: String, kind: String, label: String, amount: Double, accountAmount: Double,
                                  currency: String, createdAt: Double?) -> AwayEntry? {
        guard let createdAt else { return nil }
        let booked: Double = accountAmount != 0 ? accountAmount : amount
        let money: Double? = booked.isFinite && booked != 0 ? booked : nil
        let text: String = label.isEmpty ? (money.map { $0 > 0 ? "Money in" : "Money out" } ?? "Something changed online") : label
        let auction: Bool = kind.hasPrefix("auction")
        let shares: Bool = kind.hasPrefix("venture") || kind.hasPrefix("exchange")
        let market: Bool = kind.hasPrefix("market") || kind.hasPrefix("player_market")
        let entryKind: AwayKind = auction ? .auction : shares ? .market : .sale
        let destination: AwayDestination = auction ? .auctions : shares ? .shares : market ? .marketplace : .bank
        return AwayEntry(id: "settlement." + id, kind: entryKind, text: text, amount: money, currency: accountAmount != 0 ? nil : currency, destination: destination, at: createdAt)
    }

    public static func deal(id: String, role: String, status: String, otherName: String, title: String,
                            createdAt: Double, answeredAt: Double?) -> AwayEntry? {
        if role == "seller" && status == "pending" {
            return AwayEntry(id: "deal." + id, kind: .offer, text: "\(otherName) made an offer for \(title)",
                             needsYou: true, destination: .marketplace, at: createdAt)
        }
        if role == "buyer" && status == "discussing" {
            return AwayEntry(id: "deal." + id, kind: .offer, text: "\(otherName) made you a price for \(title)",
                             needsYou: true, destination: .marketplace, at: answeredAt ?? createdAt)
        }
        return nil
    }

    public static func shareOffer(id: String, from name: String?, company: String, sentAt: Double?) -> AwayEntry? {
        guard let sentAt else { return nil }
        return AwayEntry(id: "share." + id, kind: .decision, text: "\(name ?? "A player") offers you a share in \(company)",
                         needsYou: true, destination: .shares, at: sentAt)
    }

    public static func buyback(id: String, company: String, sentAt: Double?) -> AwayEntry? {
        guard let sentAt else { return nil }
        return AwayEntry(id: "buyback." + id, kind: .decision, text: "An offer for shares in \(company) needs your answer",
                         needsYou: true, destination: .shares, at: sentAt)
    }

    public static func friendRequest(id: String, name: String, sentAt: Double) -> AwayEntry {
        AwayEntry(id: "friend." + id, kind: .friend, text: "\(name) wants to be your friend", needsYou: true, destination: .friends, at: sentAt)
    }

    public static func gift(id: String, from name: String, item: String) -> AwayEntry {
        AwayEntry(id: "gift." + id, kind: .gift, text: "\(name) sent you \(item)", destination: .inbox)
    }

    public static func fresh(_ entries: [AwayEntry], since: Double) -> [AwayEntry] {
        ordered(entries.filter { $0.at.map { $0 > since } ?? true })
    }

    public static func ordered(_ entries: [AwayEntry]) -> [AwayEntry] {
        var seen: Set<String> = []
        let unique: [AwayEntry] = entries.filter { seen.insert($0.id).inserted }
        func group(_ e: AwayEntry) -> Int { e.needsYou ? 0 : (e.amount ?? 0) != 0 ? 1 : 2 }
        return unique.enumerated().sorted { a, b in
            let ga = group(a.element), gb = group(b.element)
            if ga != gb { return ga < gb }
            if ga == 1 {
                let x = abs(a.element.amount ?? 0), y = abs(b.element.amount ?? 0)
                if x != y { return x > y }
            }
            let s = a.element.at ?? 0, t = b.element.at ?? 0
            if s != t { return s > t }
            return a.offset < b.offset
        }
        .map { $0.element }
    }

    public static func card(_ entries: [AwayEntry], notes: [String], limit: Int) -> (lines: [AwayEntry], more: Int) {
        var all: [AwayEntry] = ordered(entries)
        let texts: Set<String> = Set(all.map { $0.text })
        var added: Set<String> = []
        for note in notes where !texts.contains(note) && added.insert(note).inserted {
            all.append(AwayEntry(id: "note." + note, kind: .message, text: note))
        }
        return (Array(all.prefix(limit)), max(0, all.count - limit))
    }
}
