import Foundation
import GameCore
import Countries
import Finance
import Businesses

public struct DueEvent: Sendable {
    public let message: Message
    public let entry: QueuedEvent
    public let outcome: IgnoreOutcome

    package init(message: Message, entry: QueuedEvent, outcome: IgnoreOutcome) {
        self.message = message
        self.entry = entry
        self.outcome = outcome
    }

    public var optionIndex: Int? {
        guard case .choice(let i) = outcome.kind else { return nil }
        let count: Int = message.options.count
        let resolved: Int = i < 0 ? count + i : i
        return message.options.indices.contains(resolved) ? resolved : nil
    }
}

public enum EventQueueRunner {
    public static func outcome(for entry: QueuedEvent) -> IgnoreOutcome {
        entry.ignore ?? EventCatalogue.ignoreOutcome(of: entry.eventID)
    }

    public static func severity(of entry: QueuedEvent) -> EventSeverity {
        entry.severity ?? EventCatalogue.severity(of: entry.eventID)
    }

    static func tone(of entry: QueuedEvent) -> String {
        let isBad: Bool = severity(of: entry) == .serious || EventCatalogue.definition(entry.eventID)?.tone == "bad"
        return isBad ? "bad" : "n"
    }

    public static func due(_ s: GameState) -> [DueEvent] {
        s.pendingEvents.compactMap { (item: (event: QueuedEvent, message: Message)) -> DueEvent? in
            guard let exp = item.message.expiresWeek, s.week >= exp else { return nil }
            return DueEvent(message: item.message, entry: item.event, outcome: outcome(for: item.event))
        }.sorted { (a: DueEvent, b: DueEvent) -> Bool in a.message.id < b.message.id }
    }

    static func snapshot(_ outcome: IgnoreOutcome?, ctx: EventEngine.Context, currency: Currency, cap: Double? = nil) -> IgnoreOutcome? {
        guard let outcome else { return nil }
        guard case .effects(let fx) = outcome.kind, !outcome.resolved else { return outcome }
        var resolved: JSONValue = EventEngine.resolve(fx, ctx, currency: currency)
        if let cap { resolved = EventPack.bounded(resolved, cap: cap) }
        return IgnoreOutcome(.effects(resolved), line: outcome.line, resolved: true)
    }

    public static func applyEffects(_ s: inout GameState, due: DueEvent, data: GameData, context fc: FinanceContext) {
        guard case .effects(let raw) = due.outcome.kind, let ci = s.companyIndex(due.message.companyID), s.companies[ci].status.isLive else { return }
        let co = s.companies[ci]
        let country = fc.country(of: co, s)
        let ctx = EventEngine.context(for: co, state: s, data: data, country: country)
        var fx: JSONValue = due.outcome.resolved ? raw : EventEngine.resolve(raw, ctx, currency: Currency(country: country, rates: fc.rates(s)))
        if fx["quit"].bool, EventEngine.isLastWorker(s, co) { fx["quit"] = 0 }
        let event = GameEvent(id: due.message.str("ev"), json: .object(["cat": .string(due.message.str("cat", "none"))]))
        EventEngine.apply(&s, companyIndex: ci, fx, ctx: ctx, event: event, data: data, context: fc)
    }

    public static func ignoredOption(_ s: GameState, due: DueEvent) -> Int? {
        guard let index = due.optionIndex else { return nil }
        guard let co = s.company(due.message.companyID), EventEngine.isLastWorker(s, co), EventEngine.losesAWorker(due.message.options[index]) else { return index }
        return due.message.options.indices.first { (i: Int) -> Bool in !EventEngine.losesAWorker(due.message.options[i]) } ?? index
    }

    public static func delegatedOption(_ s: inout GameState, due: DueEvent, quality: Double, data: GameData, context fc: FinanceContext) -> Int? {
        let options = due.message.options
        guard options.contains(where: { !$0["fx"].object.isEmpty }), let co = s.company(due.message.companyID), co.status.isLive else { return nil }
        let country = fc.country(of: co, s)
        let ctx = EventEngine.context(for: co, state: s, data: data, country: country)
        return EventEngine.choose(co, options: options, ctx: ctx, quality: quality, random: &s.random, keepLastWorker: EventEngine.isLastWorker(s, co))
    }

    public static func runHandler(_ name: String, _ s: inout GameState, due: DueEvent, data: GameData, context fc: FinanceContext) {
        switch name {
        case "shareholders": Shareholders.expired(&s, message: due.message, data: data, context: fc)
        case "claimDefault": StrategicDecisions.claimJudgedByDefault(&s, message: due.message, data: data, context: fc)
        default: break
        }
    }

    public static func close(_ s: inout GameState, due: DueEvent, pick: Int) {
        if let k = s.messages.firstIndex(where: { (m: Message) -> Bool in m.id == due.message.id }) {
            s.messages[k].set("status", "done")
            s.messages[k].set("pick", pick)
            s.messages[k].set("auto", 1)
            s.messages[k].isRead = true
        }
        s.dequeueEvent(due.message.id)
        s.note("No answer in time on \"\(due.message.title)\". \(due.outcome.line)", tone: tone(of: due.entry), companyID: due.message.companyID)
    }
}
