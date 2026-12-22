import Foundation
import GameCore
import Businesses
import Events

public enum FirstSale {
    public static let xp = 50

    public static func claimed(_ s: GameState) -> Bool { s.rest["firstSale"] != nil }

    public static func happened(_ s: GameState) -> Bool {
        s.companies.contains { (c: Company) -> Bool in
            (c.activity.total["rev"] ?? 0) > 0 || [CompanyKey.dayLog, CompanyKey.lastDayLog].contains { key in
                c.value(key)["days"].object.values.contains { (d: JSONValue) -> Bool in d["r"].double > 0 }
            }
        }
    }

    public static func claim(_ s: inout GameState) -> Bool {
        if claimed(s) { return false }
        s.rest["firstSale"] = .object(["w": .number(Double(s.week))])
        FirstSteps.claim(&s, step: .firstSale)
        return true
    }
}

public enum SessionHooks {
    public struct Reminder: Equatable, Sendable {
        public var id: String, title: String, body: String
        public var after: Double
    }

    static let banned: [String] = ["luxury", "award", "rival", "offer", "buy", "bid", "acqui", "sale", "weekly plan"]

    static func expiring(_ s: GameState) -> (message: Message, weeksLeft: Int)? {
        let open: [Message] = s.messages.filter { m in
            guard m.status == "open", let e = m.expiresWeek, e > s.week else { return false }
            let t: String = m.title.lowercased()
            return !banned.contains { t.contains($0) }
        }
        guard let m = open.min(by: { ($0.expiresWeek ?? 0) < ($1.expiresWeek ?? 0) }) else { return nil }
        return (m, (m.expiresWeek ?? s.week) - s.week)
    }

    public static func reminders(_ s: GameState, now: Date = Date()) -> [Reminder] {
        var out: [Reminder] = []
        if let hit = expiring(s) {
            let who: String = s.companies.first(where: { $0.id == hit.message.companyID })?.name ?? s.companies.first?.name ?? "Ledger"
            let weeks: String = hit.weeksLeft == 1 ? "1 week left" : "\(hit.weeksLeft) weeks left"
            out.append(Reminder(id: "ledger.expiry", title: who, body: "\(who): \(hit.message.title). \(weeks).", after: 20 * 3600))
        }
        if let g = PlayerGoals.currentLadderGoal(s) {
            out.append(Reminder(id: "ledger.goal", title: g.title, body: g.body, after: 48 * 3600))
        }
        if out.isEmpty, DeskStories.isOpen(s) {
            out.append(Reminder(id: "ledger.idle", title: "The Desk", body: "A small question is waiting on your desk.", after: 22 * 3600))
        } else if out.isEmpty, let name = s.companies.first?.name {
            out.append(Reminder(id: "ledger.idle", title: name, body: "\(name) is waiting for its next day.", after: 7 * 86400))
        }
        if let v = JointVenture.pendingVote(s, now: now.timeIntervalSince1970) {
            let weeks: String = v.weeksLeft <= 0 ? "Voting closes this week." : v.weeksLeft == 1 ? "1 week left to vote." : "\(v.weeksLeft) weeks left to vote."
            let left: String = v.hoursLeft.map { (h: Int) -> String in h <= 1 ? "Under an hour left to vote." : h < 48 ? "\(h) hours left to vote." : "\(h / 24) days left to vote." } ?? weeks
            out.append(Reminder(id: v.urgent ? "ledger.jv.urgent" : "ledger.jv.planned", title: v.companyName,
                                body: v.urgent ? "Emergency meeting: \(v.reason). \(left)" : "Board meeting waits for your vote. \(left) A vote not cast counts as an abstention.",
                                after: v.urgent ? 3 * 3600 : 20 * 3600))
        }
        return out
    }
}
