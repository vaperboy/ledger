import Foundation

public enum EventSeverity: String, Sendable, CaseIterable {
    case normal
    case serious
}

public struct IgnoreOutcome: Equatable, Sendable {
    public enum Kind: Equatable, Sendable {
        case choice(Int)
        case effects(JSONValue)
        case handler(String)
        case lapse
    }

    public var kind: Kind
    public var line: String
    public var resolved: Bool

    public init(_ kind: Kind, line: String, resolved: Bool = false) {
        self.kind = kind
        self.line = line
        self.resolved = resolved
    }

    public static func choice(_ index: Int, _ line: String) -> IgnoreOutcome { IgnoreOutcome(.choice(index), line: line) }
    public static func effects(_ fx: JSONValue, _ line: String) -> IgnoreOutcome { IgnoreOutcome(.effects(fx), line: line) }
    public static func handler(_ name: String, _ line: String) -> IgnoreOutcome { IgnoreOutcome(.handler(name), line: line) }
    public static func lapse(_ line: String) -> IgnoreOutcome { IgnoreOutcome(.lapse, line: line) }

    public var isDefined: Bool { !line.isEmpty }

    public static func parse(_ v: JSONValue, choices: [JSONValue], runsChoice: Bool) -> IgnoreOutcome? {
        guard case .object = v else { return nil }
        let line = v["t"].string
        if v["lapse"].bool { return .lapse(line) }
        if !v["fx"].isNull { return .effects(v["fx"], line) }
        guard !v["opt"].isNull else { return nil }
        let i = v["opt"].int
        if runsChoice { return .choice(i, line) }
        guard choices.indices.contains(i) else { return nil }
        return .effects(choices[i], line)
    }

    public var json: JSONValue {
        var o: [String: JSONValue] = ["t": .string(line)]
        switch kind {
        case .choice(let i): o["k"] = "choice"; o["i"] = .number(Double(i))
        case .effects(let fx): o["k"] = "fx"; o["fx"] = fx
        case .handler(let name): o["k"] = "handler"; o["h"] = .string(name)
        case .lapse: o["k"] = "lapse"
        }
        if resolved { o["r"] = true }
        return .object(o)
    }

    public init?(json v: JSONValue) {
        guard case .object = v else { return nil }
        let line = v["t"].string
        switch v["k"].string {
        case "choice": self.init(.choice(v["i"].int), line: line, resolved: v["r"].bool)
        case "fx": self.init(.effects(v["fx"]), line: line, resolved: v["r"].bool)
        case "handler": self.init(.handler(v["h"].string), line: line, resolved: v["r"].bool)
        case "lapse": self.init(.lapse, line: line, resolved: v["r"].bool)
        default: return nil
        }
    }
}

public struct QueuedEvent: Equatable, Sendable, Identifiable {
    public var id: Int
    public var eventID: String
    public var severity: EventSeverity?
    public var postedWeek: Int
    public var postedDay: Int
    public var expiresWeek: Int?
    public var ignore: IgnoreOutcome?

    public init(id: Int, eventID: String, severity: EventSeverity? = nil, postedWeek: Int, postedDay: Int, expiresWeek: Int? = nil, ignore: IgnoreOutcome? = nil) {
        self.id = id
        self.eventID = eventID
        self.severity = severity
        self.postedWeek = postedWeek
        self.postedDay = postedDay
        self.expiresWeek = expiresWeek
        self.ignore = ignore
    }

    public var json: JSONValue {
        var o: [String: JSONValue] = ["id": .number(Double(id)), "ev": .string(eventID), "w": .number(Double(postedWeek)), "d": .number(Double(postedDay))]
        if let severity { o["sv"] = .string(severity.rawValue) }
        if let expiresWeek { o["x"] = .number(Double(expiresWeek)) }
        if let ignore { o["ig"] = ignore.json }
        return .object(o)
    }

    public init(json v: JSONValue) {
        self.init(id: v["id"].int, eventID: v["ev"].string, severity: v["sv"].isNull ? nil : EventSeverity(rawValue: v["sv"].string),
                  postedWeek: v["w"].int, postedDay: v["d"].int, expiresWeek: v["x"].isNull ? nil : v["x"].int,
                  ignore: v["ig"].isNull ? nil : IgnoreOutcome(json: v["ig"]))
    }
}

public extension Message {
    var eventID: String {
        let ev = str("ev")
        if !ev.isEmpty { return ev }
        let strategic = value("data")["id"].string
        if !strategic.isEmpty { return strategic }
        let kind = value("data")["kind"].string
        if !kind.isEmpty && !actionID.isEmpty { return actionID + "." + kind }
        if !actionID.isEmpty { return actionID }
        return "inbox.question"
    }

    var isPendingQuestion: Bool { status == "open" && !options.isEmpty }
}

public extension GameState {
    var eventQueue: [QueuedEvent] {
        get { (rest[StateKey.eventQueue]?.array ?? []).map { QueuedEvent(json: $0) } }
        set { rest[StateKey.eventQueue] = newValue.isEmpty ? nil : .array(newValue.map { $0.json }) }
    }

    var pendingEvents: [(event: QueuedEvent, message: Message)] {
        eventQueue.compactMap { (q: QueuedEvent) -> (event: QueuedEvent, message: Message)? in
            guard let m = messages.first(where: { (x: Message) -> Bool in x.id == q.id }), m.isPendingQuestion else { return nil }
            return (q, m)
        }
    }

    func queuedEvent(messageID: Int) -> QueuedEvent? { eventQueue.first { (q: QueuedEvent) -> Bool in q.id == messageID } }

    mutating func enqueueEvent(_ q: QueuedEvent) {
        var list: [QueuedEvent] = eventQueue
        list.removeAll { (x: QueuedEvent) -> Bool in x.id == q.id }
        list.append(q)
        eventQueue = list
    }

    mutating func dequeueEvent(_ messageID: Int) {
        let list: [QueuedEvent] = eventQueue
        if list.contains(where: { (q: QueuedEvent) -> Bool in q.id == messageID }) { eventQueue = list.filter { (q: QueuedEvent) -> Bool in q.id != messageID } }
    }

    mutating func pruneEventQueue() {
        let open: Set<Int> = Set(messages.filter { (m: Message) -> Bool in m.isPendingQuestion }.map { (m: Message) -> Int in m.id })
        let kept: [QueuedEvent] = eventQueue.filter { (q: QueuedEvent) -> Bool in open.contains(q.id) }
        if kept.count != eventQueue.count { eventQueue = kept }
    }

    mutating func adoptOpenQuestions() {
        let known: Set<Int> = Set(eventQueue.map { (q: QueuedEvent) -> Int in q.id })
        for m in messages.reversed() where m.isPendingQuestion && !known.contains(m.id) {
            enqueueEvent(QueuedEvent(id: m.id, eventID: m.eventID, postedWeek: m.week, postedDay: m.arrivedDay ?? 0, expiresWeek: m.expiresWeek))
        }
    }

    @discardableResult
    mutating func postEvent(kind: String = MessageKind.ask, from: String, title: String, body: String, companyID: Int = 0, tone: String = "n",
                            status: String = "open", options: [JSONValue], action: String? = nil, data: JSONValue = .null,
                            expiresWeek: Int? = nil, expiryDays: Int? = nil, app: String? = nil, sev: Int? = nil, aud: String? = nil,
                            handledBy: String? = nil, route: MessageRoute? = nil,
                            event: String? = nil, severity: EventSeverity? = nil, ignore: IgnoreOutcome? = nil) -> Int {
        let due: Int? = expiresWeek ?? expiryDays.map { (d: Int) -> Int in week + max(1, (d + 6) / 7) }
        let id: Int = addMessage(kind: kind, from: from, title: title, body: body, companyID: companyID, tone: tone, status: status, options: options,
                                 action: action, data: data, expiresWeek: due, app: app, sev: sev, aud: aud, handledBy: handledBy, route: route)
        guard status == "open", !options.isEmpty, let k = messages.firstIndex(where: { (m: Message) -> Bool in m.id == id }) else { return id }
        if let event, !event.isEmpty { messages[k].set("ev", event) }
        enqueueEvent(QueuedEvent(id: id, eventID: event ?? messages[k].eventID, severity: severity, postedWeek: week, postedDay: day,
                                 expiresWeek: due, ignore: ignore))
        return id
    }
}
