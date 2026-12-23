import Foundation

public enum MessageRoute: String, Sendable, CaseIterable {
    case decision
    case alert
    case inbox
    case report
    case drop
}

extension Message {
    public var route: MessageRoute {
        get {
            if let r = MessageRoute(rawValue: str("rt")) { return r }
            if status == "open" && !options.isEmpty { return .decision }
            return isAlert ? .alert : .inbox
        }
        set { set("rt", newValue.rawValue) }
    }

    public var deferred: Bool { get { flag("later") } set { set("later", newValue) } }

    public var alertShown: Bool { get { flag("seen") } set { set("seen", newValue) } }

    public var list: MessageList {
        if route == .decision || route == .alert || kind == MessageKind.doc || !options.isEmpty || status == "open" { return .inbox }
        return .news
    }

    public var isLogLine: Bool { route == .report }

    var isPlainLine: Bool { list == .news && actionID.isEmpty && value("data").isNull && value("ev").isNull }
}

public enum MessageList: String, Sendable, CaseIterable {
    case inbox
    case news
}

public enum MessageKind {
    public static let info = "info"
    public static let ask = "ask"
    public static let decision = "decision"
    public static let doc = "doc"
    public static let note = "note"
    public static let news = "news"
    public static let press = "press"
}

public struct JournalEntry: Equatable, Sendable {
    public enum Kind: String, Sendable { case message, note }
    public var kind: Kind
    public var messageID: Int
    public var from: String
    public var title: String
    public var body: String
    public var tone: String
    public var companyID: Int
    public var route: MessageRoute
    public var week: Int
    public init(kind: Kind, messageID: Int, from: String, title: String, body: String, tone: String, companyID: Int, route: MessageRoute, week: Int) {
        self.kind = kind; self.messageID = messageID; self.from = from; self.title = title; self.body = body
        self.tone = tone; self.companyID = companyID; self.route = route; self.week = week
    }
}

public enum MessageRoutes {
    static let alertSenders: Set<String> = ["Bank", "Your lenders", "Tax office", "Lawyer for the staff",
                                            "Competition authority", "Consumer authority", "Authorities", "Your broker"]
    static let reportPrefixes: [String] = ["Monthly report from your", "Targets in ", "New booking: ", "Delivered: ",
                                           "Award: ", "Not awarded: ", "Supplier gone: ", "Late fees at ", "Late payment: ", "Last week's plan", "Rival call handled by "]
    static let reportSuffixes: [String] = [": what I did", " against the budgets"]
    static let reportTitles: Set<String> = ["Manager scorecards", "Quarterly strategy memo", "Supply ended", "Supplier ended the supply", "New supplier",
                                            "Your routine is settling in", "You are on the rich list",
                                            "Weekly briefing", "Monthly briefing"]
    static let reportSenders: Set<String> = ["Deliveries", "Market"]
    static let dropSenders: Set<String> = ["Trophy wall"]

    public static func classify(kind: String, from: String, title: String, status: String, hasOptions: Bool, tone: String, sev: Int, ownerAddressed: Bool) -> MessageRoute {
        if status == "open" && hasOptions { return ownerAddressed ? .decision : .inbox }
        if dropSenders.contains(from) || (from == "Payroll" && title.hasPrefix("Payday: ")) || title == "Supplier lists changed"
            || (from == "Ambition" && title.hasPrefix("Milestone: ")) { return .drop }
        if ownerAddressed && (from == "Your broker" || from == "Your lenders" || from == "Tax office") { return .alert }
        if ownerAddressed && tone == "bad" && (sev >= 3 || alertSenders.contains(from) || title.hasPrefix("Investigation at ")) { return .alert }
        if kind == "doc" { return .inbox }
        if reportSenders.contains(from) || reportTitles.contains(title) { return .report }
        if reportPrefixes.contains(where: { (p: String) -> Bool in title.hasPrefix(p) }) { return .report }
        if reportSuffixes.contains(where: { (p: String) -> Bool in title.hasSuffix(p) }) { return .report }
        return .inbox
    }
}

public enum NewsText {
    public static func subject(_ text: String) -> String {
        text.split(separator: " ", omittingEmptySubsequences: false).map { (word: Substring) -> String in
            figure(word) ? String(word.filter { (c: Character) -> Bool in !c.isNumber }) : String(word)
        }.joined(separator: " ")
    }

    static func figure(_ word: Substring) -> Bool {
        let chars: [Character] = Array(word)
        guard chars.contains(where: { (c: Character) -> Bool in c.isNumber }) else { return false }
        if chars.contains(where: { (c: Character) -> Bool in "%$€£¥".contains(c) }) { return true }
        for i in chars.indices.dropFirst().dropLast() where (chars[i] == "." || chars[i] == ",") && chars[i - 1].isNumber && chars[i + 1].isNumber { return true }
        return false
    }

    public static func latestPerSubject<T>(_ items: [T], week: (T) -> Int, text: (T) -> String) -> [T] {
        var seen: Set<String> = []
        return items.filter { (x: T) -> Bool in seen.insert(String(week(x)) + "|" + subject(text(x))).inserted }
    }
}

extension GameState {
    public static let newsKept = 300
    static let newsWeeksKept = 10

    public mutating func note(_ text: String, tone: String = "n", companyID: Int = 0) {
        addMessage(kind: MessageKind.note, from: "", title: text, body: "", companyID: companyID, tone: tone, route: .report)
    }

    public mutating func news(_ text: String, tone: String = "n", companyID: Int = 0) {
        addMessage(kind: MessageKind.news, from: "News", title: text, body: "", companyID: companyID, tone: tone, route: .report)
    }

    @discardableResult
    public mutating func addMessage(kind: String = MessageKind.info, from: String, title: String, body: String, companyID: Int = 0,
                                    tone: String = "n", status: String = "done", options: [JSONValue] = [], action: String? = nil,
                                    data: JSONValue = .null, expiresWeek: Int? = nil, app: String? = nil,
                                    sev: Int? = nil, aud: String? = nil, handledBy: String? = nil, route: MessageRoute? = nil, ownID: Int? = nil) -> Int {
        let owner: Bool = (aud ?? "").isEmpty || aud == "owner"
        let r: MessageRoute = route ?? MessageRoutes.classify(kind: kind, from: from, title: title, status: status, hasOptions: !options.isEmpty,
                                                              tone: tone, sev: sev ?? 0, ownerAddressed: owner)
        var m = Message(raw: [:])
        m.kind = kind
        m.from = from
        m.title = title
        m.body = body
        m.companyID = companyID
        m.tone = tone
        m.status = status
        m.week = week
        m.arrivedDay = day
        m.isRead = false
        m.route = r
        if !options.isEmpty { m.set("opts", .array(options)) }
        if let a = action { m.actionID = a }
        if !data.isNull { m.set("data", data) }
        m.expiresWeek = expiresWeek
        if let sev, sev > 0 { m.sev = min(4, sev) }
        if let aud, !aud.isEmpty, aud != "owner" { m.audience = aud }
        if let handledBy, !handledBy.isEmpty { m.handledBy = handledBy }
        let link: String = app ?? (companyID == 0 ? Self.senderApp(from) : "")
        if !link.isEmpty { m.appLink = link }
        if m.isPlainLine, let k = sameEventIndex(m) {
            messages[k].title = title
            messages[k].tone = tone
            if !body.isEmpty { messages[k].body = body }
            return messages[k].id
        }
        m.id = ownID ?? makeID()
        if r == .drop { return m.id }
        messages.insert(m, at: 0)
        if m.isPendingQuestion { enqueueEvent(QueuedEvent(id: m.id, eventID: m.eventID, postedWeek: week, postedDay: day, expiresWeek: m.expiresWeek)) }
        return m.id
    }

    private func sameEventIndex(_ m: Message) -> Int? {
        let subject: String = NewsText.subject(m.title)
        for k in messages.indices {
            let other: Message = messages[k]
            if other.week < m.week { return nil }
            if other.week == m.week, other.isPlainLine, other.companyID == m.companyID, NewsText.subject(other.title) == subject { return k }
        }
        return nil
    }

    public var inboxMessages: [Message] { messages.filter { (m: Message) -> Bool in m.list == .inbox } }

    public var worldNews: [Message] { messages.filter { (m: Message) -> Bool in m.kind == MessageKind.news } }

    public var newsMessages: [Message] { messages.filter { (m: Message) -> Bool in m.list == .news } }

    public func messages(since id: Int, list: MessageList? = nil) -> [Message] {
        messages.filter { (m: Message) -> Bool in m.id > id && (list == nil || m.list == list) }.sorted { (a: Message, b: Message) -> Bool in a.id < b.id }
    }

    public mutating func markReport(netWorth: Double) {
        rest[StateKey.weekReport] = .object(["w": .number(Double(week)), "from": .number(Double(week)), "fromID": .number(Double(nextID)),
                                             "nw0": .number(netWorth), "cash0": .number(cash)])
    }

    public var reportFromID: Int { rest[StateKey.weekReport]?["fromID"].int ?? 0 }

    public var reportLines: [Message] { messages(since: reportFromID, list: .news) }

    public func feedToday() -> [Message] {
        newsMessages.filter { (m: Message) -> Bool in m.week == week && m.arrivedDay == day }.sorted { (a: Message, b: Message) -> Bool in a.id < b.id }
    }

    var journalCursor: Int { rest[StateKey.journalCursor]?.int ?? 0 }

    private func unseenJournal() -> [Message] {
        messages(since: journalCursor).filter { (m: Message) -> Bool in m.kind != MessageKind.news && m.kind != MessageKind.press }
    }

    public var journalIsEmpty: Bool { unseenJournal().isEmpty }

    public mutating func takeJournal() -> [JournalEntry] {
        let list: [Message] = unseenJournal()
        rest[StateKey.journalCursor] = .number(Double(nextID))
        return list.map { (m: Message) -> JournalEntry in
            JournalEntry(kind: m.kind == MessageKind.note ? .note : .message, messageID: m.id, from: m.from, title: m.title, body: m.body, tone: m.tone,
                         companyID: m.companyID, route: m.route, week: m.week)
        }
    }

    public mutating func trimNews() {
        let oldest: Int = week - Self.newsWeeksKept
        var kept: Int = 0
        messages.removeAll { (m: Message) -> Bool in
            guard m.list == .news else { return false }
            kept += 1
            return kept > Self.newsKept || m.week < oldest
        }
    }

    static func senderApp(_ from: String) -> String {
        switch from {
        case "Your insurer": return "atlas"
        case "Your bank", "Bank": return "bank"
        case "The tax office", "Your accountant": return "accounting"
        case "Weather service": return "news"
        case "Supplier": return "techPro"
        case "Trophy wall": return "profile"
        default: return ""
        }
    }
}
