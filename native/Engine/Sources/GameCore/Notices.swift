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
}

public struct FeedLine: Equatable, Sendable {
    public var week: Int
    public var day: Int
    public var text: String
    public var tone: String
    public var companyID: Int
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
    static let alertSenders: Set<String> = ["Bank", "Creditors", "Your lenders", "Tax office", "Lawyer for the staff",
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
        if ownerAddressed && tone == "bad" && (sev >= 3 || alertSenders.contains(from) || title.hasPrefix("Investigation at ") || title.hasSuffix(" has gone bankrupt")
                                               || title.hasSuffix(" was sold by creditors") || title.hasSuffix(" is about to be sold")) { return .alert }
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
    static let journalKey = "evj"
    static let journalKeep = 200

    private mutating func journal(_ e: JournalEntry) {
        var list: [JSONValue] = rest[Self.journalKey]?.array ?? []
        list.append(.object(["k": .string(e.kind.rawValue), "id": .number(Double(e.messageID)), "f": .string(e.from), "t": .string(e.title),
                             "b": .string(e.body), "tone": .string(e.tone), "co": .number(Double(e.companyID)), "rt": .string(e.route.rawValue),
                             "w": .number(Double(e.week))]))
        if list.count > Self.journalKeep { list.removeFirst(list.count - Self.journalKeep) }
        rest[Self.journalKey] = .array(list)
    }

    public var journalIsEmpty: Bool { rest[Self.journalKey] == nil }

    public mutating func takeJournal() -> [JournalEntry] {
        let list: [JSONValue] = rest[Self.journalKey]?.array ?? []
        rest[Self.journalKey] = nil
        return list.map { (x: JSONValue) -> JournalEntry in
            JournalEntry(kind: JournalEntry.Kind(rawValue: x["k"].string) ?? .note, messageID: x["id"].int, from: x["f"].string, title: x["t"].string,
                         body: x["b"].string, tone: x["tone"].string, companyID: x["co"].int, route: MessageRoute(rawValue: x["rt"].string) ?? .report,
                         week: x["w"].int)
        }
    }

    @discardableResult
    private mutating func recordReportLine(_ text: String, tone: String, companyID: Int, journalled: Bool) -> Bool {
        var rep = rest[StateKey.weekReport] ?? .object(["ev": .array([]), "w": .number(Double(week))])
        var ev = rep["ev"].array
        if ev.contains(where: { (x: JSONValue) -> Bool in x["t"].string == text }) { return false }
        if journalled {
            journal(JournalEntry(kind: .note, messageID: 0, from: "", title: text, body: "", tone: tone, companyID: companyID, route: .report, week: week))
        }
        if ev.count < 300 {
            ev.append(.object(["t": .string(text), "tone": .string(tone), "co": .number(Double(companyID))]))
            rep["ev"] = .array(ev)
            rest[StateKey.weekReport] = rep
        }
        return true
    }

    public mutating func note(_ text: String, tone: String = "n", companyID: Int = 0) {
        recordReportLine(text, tone: tone, companyID: companyID, journalled: true)
    }

    public mutating func news(_ text: String, tone: String = "n", companyID: Int = 0) {
        var list = rest[StateKey.news]?.array ?? []
        let subject: String = NewsText.subject(text)
        let now: Int = week
        list.removeAll { (x: JSONValue) -> Bool in x["w"].int == now && NewsText.subject(x["t"].string) == subject }
        var item: [String: JSONValue] = ["w": .number(Double(week)), "t": .string(text), "tone": .string(tone)]
        if companyID != 0 { item["co"] = .number(Double(companyID)) }
        list.insert(.object(item), at: 0)
        if list.count > 60 { list.removeLast(list.count - 60) }
        rest[StateKey.news] = .array(list)
    }

    static let feedKey = "feedD"
    static let feedKeep = 150

    public mutating func feedLine(_ text: String, tone: String = "n", companyID: Int = 0) {
        var list: [JSONValue] = rest[Self.feedKey]?.array ?? []
        list.append(.object(["w": .number(Double(week)), "d": .number(Double(day)), "t": .string(text), "tone": .string(tone), "co": .number(Double(companyID))]))
        if list.count > Self.feedKeep { list.removeFirst(list.count - Self.feedKeep) }
        rest[Self.feedKey] = .array(list)
    }

    public var feedLines: [FeedLine] {
        (rest[Self.feedKey]?.array ?? []).map { (x: JSONValue) -> FeedLine in
            FeedLine(week: x["w"].int, day: x["d"].int, text: x["t"].string, tone: x["tone"].string, companyID: x["co"].int)
        }
    }

    public func feedToday() -> [FeedLine] { feedLines.filter { (l: FeedLine) -> Bool in l.week == week && l.day == day } }

    @discardableResult
    public mutating func addMessage(kind: String = "info", from: String, title: String, body: String, companyID: Int = 0,
                                    tone: String = "n", status: String = "done", options: [JSONValue] = [], action: String? = nil,
                                    data: JSONValue = .null, expiresWeek: Int? = nil, app: String? = nil,
                                    sev: Int? = nil, aud: String? = nil, handledBy: String? = nil, route: MessageRoute? = nil) -> Int {
        let owner: Bool = (aud ?? "").isEmpty || aud == "owner"
        let r: MessageRoute = route ?? MessageRoutes.classify(kind: kind, from: from, title: title, status: status, hasOptions: !options.isEmpty,
                                                              tone: tone, sev: sev ?? 0, ownerAddressed: owner)
        let id: Int = makeID()
        switch r {
        case .drop:
            return id
        case .report:
            recordReportLine(title, tone: tone, companyID: companyID, journalled: false)
            feedLine(title, tone: tone, companyID: companyID)
            journal(JournalEntry(kind: .message, messageID: id, from: from, title: title, body: body, tone: tone, companyID: companyID, route: .report, week: week))
            return id
        case .decision, .alert, .inbox:
            break
        }
        var m = Message(raw: [:])
        m.id = id
        m.kind = kind
        m.from = from
        m.title = title
        m.body = body
        m.companyID = companyID
        m.tone = tone
        m.status = status
        m.week = week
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
        inbox.insert(m, at: 0)
        journal(JournalEntry(kind: .message, messageID: m.id, from: from, title: title, body: body, tone: tone, companyID: companyID, route: r, week: week))
        return m.id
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

    public func hasHeadOffice(_ role: String) -> Bool {
        (rest[StateKey.headOffice]?["staff"].array ?? []).contains { $0["role"].string == role }
    }
}
