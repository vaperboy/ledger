import SwiftUI
import GameCore
import Simulation
import Countries
import Events
import Finance

struct InboxAnswer: Equatable, Sendable, Identifiable {
    var index: Int
    var title: String
    var id: Int { index }
}

struct InboxRowGroup: Equatable, Sendable, Identifiable {
    var key: String
    var label: String
    var rows: [InboxRowSummary]
    var id: String { key }
    var daysLeft: Int? { rows.compactMap(\.daysLeft).min() }
}

enum InboxEntry: Equatable, Sendable, Identifiable {
    case row(InboxRowSummary)
    case group(InboxRowGroup)

    var id: String {
        switch self {
        case .row(let r): return "r\(r.id)"
        case .group(let g): return "g" + g.key
        }
    }

    static func build(_ rows: [InboxRowSummary]) -> [InboxEntry] {
        var counts: [String: Int] = [:]
        for r in rows where r.isOpen { if let k = r.groupKey { counts[k, default: 0] += 1 } }
        var placed: Set<String> = []
        var out: [InboxEntry] = []
        for r in rows {
            guard r.isOpen, let k = r.groupKey, (counts[k] ?? 0) > 1 else { out.append(.row(r)); continue }
            if placed.contains(k) { continue }
            placed.insert(k)
            out.append(.group(InboxRowGroup(key: k, label: r.groupLabel ?? "", rows: rows.filter { $0.isOpen && $0.groupKey == k })))
        }
        return out
    }
}

struct InboxRowSummary: Equatable, Sendable, Identifiable {
    var id: Int
    var title: String
    var sender: String
    var age: String
    var body: String
    var outcome: String
    var consequence: String
    var face: MBArtKey?
    var crest: MBArtKey?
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
    var isDecision: Bool
    var isDue: Bool
    var fullTitle: String
    var caption: String
    var date: String
    var when: String
    var answers: [InboxAnswer]
    var groupKey: String?
    var groupLabel: String?
    var daysLeft: Int? = nil

    private static let bank: [String] = ["loan", "tax", "invoice", "bank", "fine", "payment", "overdraft"]
    private static let team: [String] = ["employee", "worker", "staff", "applicant", "manager", "salary"]
    private static let home: [String] = ["premises", "rent", "lease", "landlord", "property"]
    private static let market: [String] = ["rival", "competitor", "opens next door", "undercut"]
    private static let people: [String] = ["customer", "review", "complaint", "queue"]

    private static let groupLabels: [String: String] = ["staffx": "Pay requests", "mgrraise": "Pay requests", "mgrpoach": "Job offers for your manager", "ctv": "Special orders", "pvo": "Private orders"]
    private static let joiners: [String] = [" at ", " from ", " for ", " in "]

    static func shortTitle(_ raw: String, company: String) -> String {
        guard !company.isEmpty else { return raw }
        for j in joiners where raw.hasSuffix(j + company) { return String(raw.dropLast((j + company).count)) }
        return raw
    }

    static func category(_ m: Message) -> MBIcon {
        let words: String = (m.title + " " + m.body).lowercased()
        if m.actionID.hasPrefix("pay29") || bank.contains(where: { words.contains($0) }) { return .bank }
        if ["staffx", "mgrraise", "mgrpoach"].contains(m.actionID) || team.contains(where: { words.contains($0) }) { return .team }
        if ["prop", "mprop"].contains(m.actionID) || home.contains(where: { words.contains($0) }) { return .home }
        if market.contains(where: { words.contains($0) }) { return .chartUp }
        if m.actionID == "ctv" || m.actionID == "pvo" || m.actionID == "acct" || m.actionID == DailyOrders.action || people.contains(where: { words.contains($0) }) { return .person }
        return .newspaper
    }

    @MainActor
    static func make(_ m: Message, in e: GameEngine, pinned: Bool) -> InboxRowSummary {
        let open: Bool = m.status == "open"
        let text: (String) -> String = { (s: String) -> String in e.displayText(s, companyID: m.companyID) }
        let name: String = text(m.title)
        let companyName: String = m.companyID != 0 ? (e.state.company(m.companyID)?.name ?? "") : ""
        let title: String = shortTitle(name, company: companyName)
        let showsCompany: Bool = !companyName.isEmpty && e.state.companies.filter({ $0.status.isLive }).count > 1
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
        let decision: Bool = m.isManagerDecision
        let age: Int = e.state.week - m.week
        let consequence: String = (open || outcome.isEmpty) ? body : outcome
        let isDue: Bool = m.actionID == PersonalFinance.dueAction
        var answers: [InboxAnswer] = []
        if isDue && open && decision {
            answers = m.options.indices.map { (i: Int) -> InboxAnswer in InboxAnswer(index: i, title: text(m.options[i]["l"].string)) }
        }
        let handler: String = m.handledBy.isEmpty ? m.value("mgrName").string : m.handledBy
        let ageText: String = age <= 0 ? "This week" : age == 1 ? "1 week ago" : "\(age) weeks ago"
        let caption: String
        if !handler.isEmpty { caption = "Handled by " + handler }
        else if !open && !outcome.isEmpty { caption = outcome }
        else if showsCompany { caption = companyName }
        else { caption = "" }
        let sent: Int = m.week * 7 + (m.arrivedDay ?? 0)
        let dateText: String = sent == day ? "Today" : sent == day - 1 ? "Yesterday" : GameCalendar.dateString(week: sent / 7, dayOffset: sent % 7)
        let when: String = open && !expiryText.isEmpty ? expiryText : dateText
        let groupLabel: String? = open && decision ? groupLabels[m.actionID] : nil
        let tone: MBEvent.Tone
        switch m.tone {
        case "good": tone = .good
        case "bad": tone = .bad
        case "warn": tone = .warn
        default: tone = .neutral
        }
        var row = InboxRowSummary(
            id: m.id, title: title, sender: m.from, age: ageText,
            body: body, outcome: outcome, consequence: consequence, face: m.inboxFace(e).map { MBArtKey.face($0) }, crest: m.senderCrest(e), glyph: category(m),
            tone: tone, isOpen: open, isUnread: open || !m.isRead, isPinned: pinned, expiry: fraction, expiryText: expiryText,
            weeksLeft: left, handledBy: handler, hasReport: e.messageDocument(messageID: m.id) != nil, hasDocument: m.doc != nil,
            isDecision: decision,
            isDue: isDue, fullTitle: name, caption: caption, date: dateText, when: when, answers: answers,
            groupKey: groupLabel, groupLabel: groupLabel)
        row.daysLeft = open ? m.expiresWeek.map { max(0, $0 * 7 - day) } : nil
        return row
    }
}

extension InboxRowSummary {
    var needsAnswer: Bool { isOpen }
}

extension InboxSummary {
    var featuredCardID: Int? {
        (InboxEntry.build(pinnedAsking) + askingSections.flatMap { InboxEntry.build($0.rows) }).firstCardID
    }
}

extension Array where Element == InboxEntry {
    var firstCardID: Int? {
        for entry in self {
            if case .row(let r) = entry, r.isDecisionCard { return r.id }
        }
        return nil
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

enum InboxFilter: String, CaseIterable, Hashable, Sendable {
    case needsYou = "Needs you"
    case people = "People"
    case money = "Money"
    case handled = "Handled"
    case all = "All"

    func includes(_ m: Message) -> Bool {
        let needs: Bool = m.status == "open" && m.isOwnerAddressed
        switch self {
        case .needsYou: return needs
        case .people: return InboxKind.of(m) == .team || InboxKind.of(m) == .customers
        case .money: return InboxKind.of(m) == .money
        case .handled: return !needs
        case .all: return true
        }
    }
}

private struct InboxGroup {
    var id: String
    var title: String
    var messages: [Message]
}

private func byDay(_ sections: [InboxSection], today: Int) -> [InboxGroup] {
    let needs: [InboxGroup] = sections.filter { (s: InboxSection) -> Bool in s.id == "needs" }.map { (s: InboxSection) -> InboxGroup in InboxGroup(id: s.id, title: s.title, messages: s.messages) }
    let rest: [Message] = sections.filter { (s: InboxSection) -> Bool in s.id != "needs" }.flatMap { (s: InboxSection) -> [Message] in s.messages }
    let dayOf: (Message) -> Int = { (m: Message) -> Int in m.week * 7 + (m.arrivedDay ?? 0) }
    let grouped: [Int: [Message]] = Dictionary(grouping: rest, by: dayOf)
    let days: [InboxGroup] = grouped.keys.sorted(by: >).map { (day: Int) -> InboxGroup in
        let title: String = day >= today ? "Today" : day == today - 1 ? "Yesterday" : GameCalendar.dateString(week: day / 7, dayOffset: day % 7)
        let messages: [Message] = (grouped[day] ?? []).sorted { (a: Message, b: Message) -> Bool in a.id > b.id }
        return InboxGroup(id: "day-\(day)", title: title, messages: messages)
    }
    return needs + days
}

struct InboxSummary: Equatable, Sendable {
    var waiting: Int
    var unread: Int
    var pinned: [InboxRowSummary]
    var sections: [InboxRowSection]
    var payroll: [String]
    var hidden: Int
    var companies: [InboxCompany]
    var kinds: [InboxKind]
    var isEmpty: Bool
    var dueToday: Int = 0

    var pinnedAsking: [InboxRowSummary] { pinned.filter { $0.needsAnswer } }
    var pinnedOther: [InboxRowSummary] { pinned.filter { !$0.needsAnswer } }
    var askingSections: [InboxRowSection] { sections.filter { $0.id == "needs" } }
    var otherSections: [InboxRowSection] { sections.filter { $0.id != "needs" } }

    @MainActor
    static func make(_ e: GameEngine, filter: InboxFilter, query: String, companyFilter: Int?, limit: Int, pinned: Set<Int>, kind: InboxKind? = nil) -> InboxSummary {
        let q: String = query.trimmingCharacters(in: .whitespaces).lowercased()
        let matching: [Message] = listed(e, filter: filter, companyFilter: companyFilter).filter { (m: Message) -> Bool in
            if q.isEmpty { return true }
            let co: String = m.companyID != 0 ? (e.state.company(m.companyID)?.name ?? "") : ""
            return [m.title, m.body, m.from, co].contains { (s: String) -> Bool in e.displayText(s, companyID: m.companyID).lowercased().contains(q) }
        }
        let tagged: [(message: Message, kind: InboxKind)] = matching.map { (m: Message) -> (message: Message, kind: InboxKind) in (m, InboxKind.of(m)) }
        let present: Set<InboxKind> = Set(tagged.map { $0.kind })
        let list: [Message] = tagged.filter { kind == nil || $0.kind == kind }.map { $0.message }
        let allAlerts: [PayrollAlert] = e.payrollAlerts()
        let alerts: [PayrollAlert] = q.isEmpty && filter != .handled && filter != .people && (kind == nil || kind == .money) ? allAlerts.filter { companyFilter == nil || $0.companyID == companyFilter } : []
        let payroll: [String] = alerts.map { (a: PayrollAlert) -> String in
            let cur: Currency = e.state.company(a.companyID).map { (c: Company) -> Currency in e.currency(for: c) } ?? e.homeCurrency
            return "Payroll \(cur.amount(a.amount)) is late. \(a.reason) It is paid on the 15th once you have the cash."
        }
        let waiting: Int = e.pendingDecisionCount
        let counted: [Message] = filter == .needsYou && kind == nil && companyFilter == nil && q.isEmpty ? listed(e, filter: .all, companyFilter: nil) : list
        let unread: Int = counted.filter { (m: Message) -> Bool in !m.isRead && !DecisionPopups.countsForBadge(m) }.count
        let sectioned: [InboxSection] = InboxLayout.sections(list, week: e.state.week)
        let plain: [InboxGroup] = sectioned.map { (s: InboxSection) -> InboxGroup in InboxGroup(id: s.id, title: s.title, messages: s.messages) }
        let layout: [InboxGroup]
        switch filter {
        case .all, .people, .money: layout = byDay(sectioned, today: e.state.week * 7 + e.state.day)
        case .handled: layout = plain.filter { $0.id == "handled" } + plain.filter { $0.id != "handled" }
        case .needsYou: layout = plain
        }
        var left: Int = limit
        var hidden = 0
        var pinnedRows: [InboxRowSummary] = []
        var sections: [InboxRowSection] = []
        for s in layout {
            var rows: [InboxRowSummary] = []
            for m in s.messages {
                if pinned.contains(m.id) {
                    pinnedRows.append(InboxRowSummary.make(m, in: e, pinned: true))
                } else if left > 0 {
                    rows.append(InboxRowSummary.make(m, in: e, pinned: false))
                    left -= 1
                } else {
                    hidden += 1
                }
            }
            if !rows.isEmpty { sections.append(InboxRowSection(id: s.id, title: filter == .all || filter == .people || filter == .money ? s.title : "", rows: rows)) }
        }
        let ids: [Int] = Array(Set(e.state.inboxMessages.map { $0.companyID })).sorted { (e.state.company($0)?.name ?? "") < (e.state.company($1)?.name ?? "") }
        let companies: [InboxCompany] = ids.map { (id: Int) -> InboxCompany in
            InboxCompany(id: id, name: id == 0 ? "Group and personal" : (e.state.company(id)?.name ?? "A former company"))
        }
        let today: Int = e.state.week * 7 + e.state.day
        let dueToday: Int = e.needsYou.filter { (m: Message) -> Bool in m.expiresWeek.map { $0 * 7 - today <= 1 } ?? false }.count
        return InboxSummary(waiting: waiting, unread: unread, pinned: pinnedRows, sections: sections, payroll: payroll,
                            hidden: hidden, companies: companies, kinds: InboxKind.allCases.filter { present.contains($0) }, isEmpty: list.isEmpty && alerts.isEmpty,
                            dueToday: dueToday)
    }

    @MainActor
    static func listed(_ e: GameEngine, filter: InboxFilter, companyFilter: Int?) -> [Message] {
        let needs: Set<Int> = Set(e.needsYou.map { $0.id })
        return e.state.inboxMessages.filter { (m: Message) -> Bool in
            if !filter.includes(m) { return false }
            if m.status == "open", m.isOwnerAddressed, !m.options.isEmpty, !needs.contains(m.id) { return false }
            if let c = companyFilter, m.companyID != c { return false }
            return true
        }
    }

    @MainActor
    static func count(_ e: GameEngine, filter: InboxFilter, companyFilter: Int?, kind: InboxKind?) -> Int {
        listed(e, filter: filter, companyFilter: companyFilter).filter { (m: Message) -> Bool in kind == nil || InboxKind.of(m) == kind }.count
    }
}
