import Foundation
import GameCore
import Businesses

public struct EventChoice: Sendable, Equatable {
    public let label: String
    public let detail: String
    public let effects: JSONValue
}

public struct EventDefinition: Sendable {
    public enum Source: String, Sendable, CaseIterable {
        case library
        case pack
        case decision
        case strategic
        case code
    }

    public let id: String
    public let source: Source
    public let title: String
    public let tone: String
    public let severity: EventSeverity
    public let interactive: Bool
    public let choices: [EventChoice]
    public let ignoreOutcome: IgnoreOutcome
    public let expiryDays: Int
    public let trigger: EventTrigger

    init(id: String, source: Source, title: String, tone: String = "n", severity: EventSeverity = .normal, interactive: Bool = true,
         choices: [EventChoice] = [], ignoreOutcome: IgnoreOutcome, expiryDays: Int, trigger: EventTrigger = EventTrigger()) {
        self.id = id
        self.source = source
        self.title = title
        self.tone = tone
        self.severity = severity
        self.interactive = interactive
        self.choices = choices
        self.ignoreOutcome = ignoreOutcome
        self.expiryDays = expiryDays
        self.trigger = trigger
    }
}

public enum EventCatalogue {
    public static let unanswered = IgnoreOutcome.lapse("Nobody answered in time, so nothing was done.")
    static let noChoice = IgnoreOutcome.lapse("Applies at once, with no question to answer.")

    public static let all: [EventDefinition] = build()

    public static let byID: [String: EventDefinition] = Dictionary(all.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })

    public static func definition(_ id: String) -> EventDefinition? {
        if let exact = byID[id] { return exact }
        guard let root = id.split(separator: ".").first, root.count < id.count else { return nil }
        return byID[String(root)]
    }

    public static func severity(of id: String) -> EventSeverity { definition(id)?.severity ?? .normal }

    public static func ignoreOutcome(of id: String) -> IgnoreOutcome { definition(id)?.ignoreOutcome ?? unanswered }

    static func build() -> [EventDefinition] {
        var list: [EventDefinition] = []
        list += libraryDefinitions()
        list += packDefinitions()
        list += decisionDefinitions()
        list += strategicDefinitions()
        list += aftermathDefinitions()
        list += CodeEvents.definitions
        return list
    }

    static func definition(game e: GameEvent, source: EventDefinition.Source, title: String) -> EventDefinition {
        let interactive = !e.options.isEmpty
        let fallback = interactive ? unanswered : noChoice
        return EventDefinition(id: e.id, source: source, title: title, tone: e.tone, severity: e.severity, interactive: interactive,
                               choices: e.options.map { (o: GameEvent.Option) -> EventChoice in EventChoice(label: o.label, detail: o.detail, effects: o.effects) },
                               ignoreOutcome: e.ignore ?? fallback, expiryDays: max(1, e.expiresAfterWeeks) * 7, trigger: e.trigger)
    }

    static func libraryDefinitions() -> [EventDefinition] {
        guard let library = try? EventLibrary.bundled() else { return [] }
        return library.events.values.sorted { (a: GameEvent, b: GameEvent) -> Bool in a.id < b.id }.map { (e: GameEvent) -> EventDefinition in
            definition(game: e, source: .library, title: e.text)
        }
    }

    static func packDefinitions() -> [EventDefinition] {
        EventPack.events.map { (p: PackEvent) -> EventDefinition in definition(game: p.event, source: .pack, title: p.title) }
    }

    static func decisionDefinitions() -> [EventDefinition] {
        DataDecisions.specs.map { (d: DecisionSpec) -> EventDefinition in
            EventDefinition(id: d.id, source: .decision, title: d.title, tone: d.tone, severity: d.severity,
                            choices: d.choices.map { (c: DecisionSpec.Choice) -> EventChoice in EventChoice(label: c.label, detail: c.detail, effects: c.effects) },
                            ignoreOutcome: d.ignore ?? unanswered, expiryDays: d.expiryWeeks * 7, trigger: d.trigger)
        }
    }

    static func aftermathDefinitions() -> [EventDefinition] {
        Aftermath.templates.keys.sorted().compactMap { (kind: String) -> EventDefinition? in
            Aftermath.event(kind).map { (e: GameEvent) -> EventDefinition in definition(game: e, source: .library, title: e.text) }
        }
    }

    static let seriousStrategic: Set<String> = ["g_bigcustgo", "e_execleave"]
    static let ignoredChoice: [String: Int] = ["e_audit": 2]
    static let ignoredHandler: [String: IgnoreOutcome] = ["x_claim": .handler("claimDefault", "Nobody answered the claim, so the court gave judgment by default for part of it.")]

    static func strategicDefinitions() -> [EventDefinition] {
        let data = Set(DataDecisions.specs.map { (d: DecisionSpec) -> String in d.id })
        return StrategicDecisions.definitions.filter { !data.contains($0.id) }.map { (d: StrategicDecisions.Def) -> EventDefinition in
            let serious: Bool = d.cls == "crisis" || seriousStrategic.contains(d.id)
            let choices: [EventChoice] = d.opts.map { (o: StrategicDecisions.Opt) -> EventChoice in EventChoice(label: o.label, detail: o.detail, effects: .null) }
            guard !choices.isEmpty else {
                return EventDefinition(id: d.id, source: .strategic, title: d.id, tone: d.tone, severity: serious ? .serious : .normal, interactive: false,
                                       ignoreOutcome: noChoice, expiryDays: d.exp * 7)
            }
            if let handler = ignoredHandler[d.id] {
                return EventDefinition(id: d.id, source: .strategic, title: d.id, tone: d.tone, severity: serious ? .serious : .normal, choices: choices,
                                       ignoreOutcome: handler, expiryDays: d.exp * 7)
            }
            let pick: Int = min(max(0, ignoredChoice[d.id] ?? d.def), choices.count - 1)
            return EventDefinition(id: d.id, source: .strategic, title: d.id, tone: d.tone, severity: serious ? .serious : .normal, choices: choices,
                                   ignoreOutcome: .choice(pick, "Nobody answered in time, so nothing changed: \(choices[pick].label)."), expiryDays: d.exp * 7)
        }
    }
}
