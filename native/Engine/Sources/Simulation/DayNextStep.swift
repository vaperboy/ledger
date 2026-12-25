import Foundation
import GameCore

public struct DayNextStep: Equatable, Sendable {
    public var title: String
    public var detail: String
    public var buttonTitle: String
    public var action: Suggestion.Action
}

public extension GameEngine {
    func dayNextStep() -> DayNextStep? {
        let open: [Message] = openDecisions
        if let m = open.first(where: { $0.isAlert }) { return step(for: m) }
        let withExpiry: [Message] = open.filter { $0.expiresWeek != nil }.sorted { ($0.expiresWeek ?? 0) < ($1.expiresWeek ?? 0) }
        if let m = withExpiry.first { return step(for: m) }
        if let s = suggestions(limit: 8).first(where: { $0.tone != .neutral }) {
            return DayNextStep(title: s.title, detail: s.detail, buttonTitle: s.actionLabel, action: s.action)
        }
        if let g = PlayerGoals.currentLadderGoal(state) {
            return DayNextStep(title: g.title, detail: g.body, buttonTitle: g.button.isEmpty ? "See goals" : g.button, action: .openGoal(g.link))
        }
        return nil
    }

    private func step(for m: Message) -> DayNextStep {
        var detail: String = Self.firstSentence(m.body)
        if let e = m.expiresWeek {
            let n: Int = max(0, e - state.week)
            detail = n == 0 ? "Closes this week." : "Closes in \(n) week\(n == 1 ? "" : "s")."
        }
        return DayNextStep(title: m.title, detail: detail, buttonTitle: m.options.isEmpty ? "Open Inbox" : "Decide", action: .openMessage(m.id))
    }

    static func firstSentence(_ text: String) -> String {
        let t: String = text.trimmingCharacters(in: .whitespacesAndNewlines)
        var end: String.Index = t.endIndex
        for (idx, ch) in zip(t.indices, t) where ch == "." || ch == "!" || ch == "?" {
            end = idx
            break
        }
        var first: String = String(t[t.startIndex..<end]).trimmingCharacters(in: .whitespaces)
        if first.isEmpty { first = t }
        if let last = first.last, last != "." && last != "!" && last != "?" { first += "." }
        return first
    }
}

public extension GameEngine {
    func cashByEntity() -> [Int: Double] {
        var out: [Int: Double] = [-1: state.cash]
        for co in state.companies { out[co.id] = state.cash }
        return out
    }

    func cashMoved(since before: [Int: Double]) -> (moneyIn: Double, moneyOut: Double) {
        var inflow = 0.0, outflow = 0.0
        for (id, now) in cashByEntity() {
            let delta = now - (before[id] ?? now)
            if delta > 0 { inflow += delta } else { outflow -= delta }
        }
        return (inflow, outflow)
    }
}
