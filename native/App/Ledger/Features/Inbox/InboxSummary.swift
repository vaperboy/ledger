import SwiftUI
import GameCore
import Simulation
import Countries
import Events
import Finance

struct InboxRowSummary: Equatable, Sendable, Identifiable {
    var id: Int
    var title: String
    var sender: String
    var age: String
    var body: String
    var outcome: String
    var consequence: String
    var face: MBArtKey?
    var glyph: MBIcon
    var tone: MBEvent.Tone
    var isOpen: Bool
    var isUnread: Bool
    var isPinned: Bool
    var expiry: Double?
    var expiryText: String
    var weeksLeft: Int?
    var handledBy: String
    var hasReport: Bool
    var hasDocument: Bool
    var isGuided: Bool
    var talkID: String?
    var lastLine: String
    var status: MBTalkStatus
    var dueOptions: [String]

    private static let bank: [String] = ["loan", "tax", "invoice", "bank", "fine", "payment", "overdraft"]
    private static let team: [String] = ["employee", "worker", "staff", "applicant", "manager", "salary"]
    private static let home: [String] = ["premises", "rent", "lease", "landlord", "property"]
    private static let market: [String] = ["rival", "competitor", "opens next door", "undercut"]
    private static let people: [String] = ["customer", "review", "complaint", "queue"]

    static func category(_ m: Message) -> MBIcon {
        let words: String = (m.title + " " + m.body).lowercased()
        if m.actionID.hasPrefix("pay29") || bank.contains(where: { words.contains($0) }) { return .bank }
        if ["staffx", "mgrraise", "mgrpoach"].contains(m.actionID) || team.contains(where: { words.contains($0) }) { return .team }
        if ["prop", "mprop", "mfind11"].contains(m.actionID) || home.contains(where: { words.contains($0) }) { return .home }
        if market.contains(where: { words.contains($0) }) { return .chartUp }
        if m.actionID == "ctv" || m.actionID == "acct" || people.contains(where: { words.contains($0) }) { return .person }
        return .newspaper
    }

    @MainActor
    static func make(_ m: Message, in e: GameEngine, pinned: Bool, guided: Bool, talks: MBTalkArchive) -> InboxRowSummary {
        let open: Bool = m.status == "open"
        let text: (String) -> String = { (s: String) -> String in e.displayText(s, companyID: m.companyID).tidyMoney }
        let name: String = text(m.title)
        var title: String = name
        if m.companyID != 0, e.state.companies.filter({ $0.status.isLive }).count > 1, let co = e.state.company(m.companyID), !name.contains(co.name) {
            title = co.name + " \u{00B7} " + name
        }
        let outcome: String = e.answeredOutcome(m).map(text) ?? ""
        let body: String = text(m.body)
        let day: Int = e.state.week * 7 + e.state.day
        var fraction: Double? = nil
        var expiryText = ""
        var left: Int? = nil
        if open, let exp = m.expiresWeek {
            let total = Double(max(1, exp - m.week) * 7)
            fraction = min(1, max(0, Double(exp * 7 - day) / total))
            left = exp - e.state.week
            expiryText = (left ?? 0) > 0 ? "\(left ?? 0)w left" : "This week"
        }
        let question: Bool = open && m.isOwnerAddressed && !m.options.isEmpty && m.doc == nil
        let key = "decision.\(m.id)"
        let stored: MBTalk? = talks.talk(id: key)
        let age: Int = e.state.week - m.week
        let consequence: String = (open || outcome.isEmpty) ? body : outcome
        let lastLine: String = stored?.messages.last(where: { !$0.text.isEmpty })?.text ?? consequence
        let isDue: Bool = m.actionID == PersonalFinance.dueAction
        let tone: MBEvent.Tone
        switch m.tone {
        case "good": tone = .good
        case "bad": tone = .bad
        case "warn": tone = .warn
        default: tone = .neutral
        }
        return InboxRowSummary(
            id: m.id, title: title, sender: m.from, age: age <= 0 ? "This week" : age == 1 ? "1 week ago" : "\(age) weeks ago",
            body: body, outcome: outcome, consequence: consequence, face: m.inboxFace(e).map { MBArtKey.face($0) }, glyph: category(m),
            tone: tone, isOpen: open, isUnread: open || !m.isRead, isPinned: pinned, expiry: fraction, expiryText: expiryText,
            weeksLeft: left, handledBy: m.handledBy, hasReport: e.messageDocument(messageID: m.id) != nil, hasDocument: m.doc != nil,
            isGuided: guided, talkID: question && !isDue ? key : stored?.id, lastLine: lastLine,
            status: question ? .needsAnswer : (stored?.status ?? .resolved),
            dueOptions: isDue && question ? m.options.map { (o: JSONValue) -> String in text(o["l"].string) } : [])
    }
}

struct InboxRowSection: Equatable, Sendable, Identifiable {
    var id: String
    var title: String
    var rows: [InboxRowSummary]
}

struct InboxCompany: Equatable, Sendable, Identifiable {
    var id: Int
    var name: String
}

struct InboxSummary: Equatable, Sendable {
    var waiting: Int
    var waitingNote: String
    var unread: Int
    var pinned: [InboxRowSummary]
    var sections: [InboxRowSection]
    var payroll: [String]
    var hidden: Int
    var companies: [InboxCompany]
    var isEmpty: Bool

    @MainActor
    static func make(_ e: GameEngine, query: String, companyFilter: Int?, limit: Int, pinned: Set<Int>,
                     showsInInbox: (Message) -> Bool, guide: [Int], talks: MBTalkArchive) -> InboxSummary {
        let q: String = query.trimmingCharacters(in: .whitespaces).lowercased()
        let list: [Message] = e.state.inbox.filter { (m: Message) -> Bool in
            if !showsInInbox(m) { return false }
            if let c = companyFilter, m.companyID != c { return false }
            if q.isEmpty { return true }
            let co: String = m.companyID != 0 ? (e.state.company(m.companyID)?.name ?? "") : ""
            return [m.title, m.body, m.from, co].contains { (s: String) -> Bool in e.displayText(s, companyID: m.companyID).lowercased().contains(q) }
        }
        let alerts: [PayrollAlert] = q.isEmpty ? e.payrollAlerts().filter { companyFilter == nil || $0.companyID == companyFilter } : []
        let payroll: [String] = alerts.map { (a: PayrollAlert) -> String in
            let cur: Currency = e.state.company(a.companyID).map { (c: Company) -> Currency in e.currency(for: c) } ?? e.homeCurrency
            return "Payroll \(cur.display(a.amount)) is late. \(a.reason) It is paid on the 15th once the company has the cash.".tidyText
        }
        let questions: [Message] = list.filter { (m: Message) -> Bool in m.status == "open" && m.isOwnerAddressed }
        let waiting: Int = questions.count + alerts.count
        let unread: Int = list.filter { (m: Message) -> Bool in !m.isRead || m.status == "open" }.count
        var note: String
        if waiting > 0 {
            let soonest: Int? = questions.compactMap { (m: Message) -> Int? in m.expiresWeek.map { $0 - e.state.week } }.min()
            if let left = soonest {
                note = left <= 0 ? "The first one expires this week." : "The first one expires in \(left) week\(left == 1 ? "" : "s")."
            } else {
                note = ""
            }
        } else {
            note = unread > 0 ? "\(unread) unread" : "All read"
        }
        let layout: [InboxSection] = InboxLayout.sections(list, week: e.state.week, infoFirst: !guide.isEmpty)
        var left: Int = limit
        var hidden = 0
        var pinnedRows: [InboxRowSummary] = []
        var sections: [InboxRowSection] = []
        for s in layout {
            var rows: [InboxRowSummary] = []
            for m in s.messages {
                if pinned.contains(m.id) {
                    pinnedRows.append(InboxRowSummary.make(m, in: e, pinned: true, guided: false, talks: talks))
                } else if left > 0 {
                    rows.append(InboxRowSummary.make(m, in: e, pinned: false, guided: guide.contains(m.id), talks: talks))
                    left -= 1
                } else {
                    hidden += 1
                }
            }
            if !rows.isEmpty { sections.append(InboxRowSection(id: s.id, title: s.title, rows: rows)) }
        }
        let ids: [Int] = Array(Set(e.state.inbox.map { $0.companyID })).sorted { (e.state.company($0)?.name ?? "") < (e.state.company($1)?.name ?? "") }
        let companies: [InboxCompany] = ids.map { (id: Int) -> InboxCompany in
            InboxCompany(id: id, name: id == 0 ? "Group and personal" : (e.state.company(id)?.name ?? "A former company"))
        }
        return InboxSummary(waiting: waiting, waitingNote: note, unread: unread, pinned: pinnedRows, sections: sections, payroll: payroll,
                            hidden: hidden, companies: companies, isEmpty: list.isEmpty && alerts.isEmpty)
    }
}
