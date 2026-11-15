import Foundation
import GameCore

/// How a company with several owners is run: the largest shareholder (the chair) runs operations,
/// every owner is paid by share, and major decisions go by shares with the chair breaking a tie.
public enum CoOwnership {
    public struct Stake: Equatable, Sendable {
        public var id: String
        public var name: String
        public var shares: Double
        /// Week the holder came in; the earlier holder wins a tie for the chair.
        public var since: Int
        public var isYou: Bool

        public init(id: String, name: String, shares: Double, since: Int, isYou: Bool = false) {
            self.id = id; self.name = name; self.shares = shares; self.since = since; self.isYou = isYou
        }
    }

    /// Decisions that go to the owners by shares: closing, selling, a new manager, a payout, a new location or big borrowing.
    public static let majorKinds: [String] = ["close", "sell", "ceo", "dividend", "open", "invest"]

    static let tolerance = 1e-9

    /// The largest holder; equal holdings go to the earlier holder, then to the one listed first.
    public static func chair(_ stakes: [Stake]) -> Stake? {
        var best: Stake?
        for x in stakes where x.shares > 0 {
            guard let b = best else { best = x; continue }
            if x.shares > b.shares + tolerance || (abs(x.shares - b.shares) <= tolerance && x.since < b.since) { best = x }
        }
        return best
    }

    /// Everyone who holds shares in the company, you first.
    public static func stakes(_ co: Company, youName: String) -> [Stake] {
        var c = co
        _ = CapTable.normalise(&c)
        let t = CapTable.read(c)
        var out = [Stake(id: "you", name: youName, shares: Double(t.you), since: c.foundedWeek, isYou: true)]
        for (n, h) in c.value("holders").array.enumerated() where h["sh"].int > 0 {
            out.append(Stake(id: "h\(n)", name: h["name"].string, shares: Double(h["sh"].int), since: h["w0"].isNull ? c.foundedWeek : h["w0"].int))
        }
        return out
    }

    /// True when more than one holder owns the company.
    public static func isShared(_ stakes: [Stake]) -> Bool { stakes.filter { $0.shares > 0 }.count > 1 }

    /// The holder's share of the total, 0 to 100.
    public static func percent(_ x: Stake, in stakes: [Stake]) -> Double {
        let total = stakes.reduce(0) { $0 + max(0, $1.shares) }
        return total > 0 ? x.shares / total * 100 : 0
    }

    /// A majority by shares carries; an exact split is decided by the chair's own vote.
    public static func passes(_ stakes: [Stake], yes: Set<String>) -> Bool {
        let total = stakes.reduce(0) { $0 + max(0, $1.shares) }
        let yesShares = stakes.filter { yes.contains($0.id) }.reduce(0) { $0 + max(0, $1.shares) }
        if abs(yesShares * 2 - total) <= tolerance * max(1, total) {
            guard let c = chair(stakes) else { return false }
            return yes.contains(c.id)
        }
        return yesShares * 2 > total
    }

    /// Only the chair sets prices, hiring and settings; with a single owner that is always you.
    public static func youRunOperations(_ stakes: [Stake]) -> Bool { chair(stakes)?.isYou ?? true }

    /// One short line for the boardroom.
    public static func rule(_ stakes: [Stake]) -> String {
        guard isShared(stakes), let c = chair(stakes) else { return "You own it alone and decide everything." }
        let lead = c.isYou ? "You run it" : "\(c.name) runs it"
        return "\(lead) as the largest owner. Profit and votes go by shares; a tie goes to the chair."
    }
}

// MARK: - The boardroom as a room with seats

extension CoOwnership {
    /// A holder with this share or more takes a director seat.
    public static let seatFromPercent = 20.0

    public struct Member: Identifiable, Equatable, Sendable {
        public var id: String
        public var personID: Int?
        public var name: String
        public var title: String
        public var percent: Double?
        public var isYou: Bool
        public var isChair: Bool
    }

    public struct Invitee: Identifiable, Equatable, Sendable {
        public var id: String { name }
        public var name: String
        public var percent: Double
    }

    public struct Room: Equatable, Sendable {
        public var members: [Member]
        public var capacity: Int
        public var empty: Int
        public var invitees: [Invitee]
        public var rule: String
        public var shared: Bool
        public var youRun: Bool
    }

    /// Owners first (chair on top), then the people who sit or advise, the free seats and the holders who could earn one.
    public static func room(_ s: GameState, key: String) -> Room {
        let cos = ManagerModel.boardCompanies(s, key: key)
        let primary: Company? = cos.first
        let list: [Stake] = primary.map { stakes($0, youName: s.player.name) } ?? []
        let chairID: String? = chair(list)?.id
        let held: [JSONValue] = primary?.value("holders").array ?? []
        var members: [Member] = []
        let ordered = list.sorted { (a: Stake, b: Stake) -> Bool in a.shares != b.shares ? a.shares > b.shares : a.since < b.since }
        for x in ordered {
            var pid: Int? = nil
            if !x.isYou, x.id.hasPrefix("h"), let n = Int(x.id.dropFirst()), held.indices.contains(n), !held[n]["npc"].isNull, s.people[held[n]["npc"].int] != nil {
                pid = held[n]["npc"].int
            }
            let leads: Bool = x.id == chairID
            members.append(Member(id: x.id, personID: pid, name: x.name, title: leads ? "Chair" : (x.isYou ? "Owner" : "Co-owner"),
                                  percent: percent(x, in: list), isYou: x.isYou, isChair: leads))
        }
        let seats = ManagerModel.seats(s, key: key)
        let ownerSeats = Set(seats.filter { $0.isOwner }.map { $0.id })
        for v in ManagerModel.voters(s, key: key) {
            if v.type == "owner" { continue }
            if let pid = v.personID, ownerSeats.contains(pid) { continue }
            members.append(Member(id: v.id, personID: v.personID, name: v.name, title: v.title, percent: nil, isYou: false, isChair: false))
        }
        let capacity = ManagerModel.maxBoard - 2
        let empty = max(0, capacity - seats.count)
        var invitees: [Invitee] = []
        if empty > 0 {
            for x in ordered where !x.isYou && x.shares > 0 && percent(x, in: list) < seatFromPercent {
                invitees.append(Invitee(name: x.name, percent: percent(x, in: list)))
            }
        }
        return Room(members: members, capacity: capacity, empty: empty, invitees: Array(invitees.prefix(3)), rule: rule(list),
                    shared: isShared(list), youRun: youRunOperations(list))
    }
}
