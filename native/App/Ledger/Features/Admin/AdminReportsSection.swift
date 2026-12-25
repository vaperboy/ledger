import SwiftUI

struct AdminReports: Decodable, Equatable, Sendable {
    var open: Int
    var rows: [AdminReport]
}

struct AdminCeilingList: Decodable, Equatable, Sendable {
    struct Row: Decodable, Equatable, Identifiable, Sendable {
        var id: String
        var name: String
        var days: Int
    }

    var rows: [Row]
}

struct AdminReport: Decodable, Equatable, Identifiable, Sendable {
    struct Written: Decodable, Equatable, Identifiable, Sendable {
        var kind: String
        var ref: String
        var text: String
        var id: String { kind + ":" + ref }

        var title: String {
            switch kind {
            case "name": return "Player name"
            case "chat": return "Message"
            case "note": return "Guest book note"
            case "company": return "Company name"
            case "listing": return "Company for sale"
            case "exchange": return "Exchange name"
            case "venture": return "Shared company"
            case "manifesto": return "Election text"
            case "application": return "Application note"
            case "commitment": return "Group text"
            case "home": return "Home title"
            case "brand": return "Brand name"
            case "office": return "Office name"
            case "centre": return "Shopping centre name"
            case "loan": return "Lent piece"
            case "supply": return "Supplier name"
            default: return "Text"
            }
        }
    }

    var id: String
    var at: Double
    var reason: String
    var note: String
    var status: String
    var action: String
    var reporter: String
    var targetId: String?
    var target: String
    var chatStopped: Bool
    var listingStopped: Bool
    var content: [Written]

    var overdue: Bool { status == "open" && Date().timeIntervalSince1970 - at > 86_400 }
}

enum AdminReportWords {
    static func age(_ seconds: TimeInterval) -> String {
        let minutes = Int(max(0, seconds) / 60)
        if minutes < 60 { return "\(max(1, minutes)) min" }
        if minutes < 1440 { return "\(minutes / 60) h" }
        let days = minutes / 1440
        return days == 1 ? "Yesterday" : "\(days) days"
    }

    static func waiting(_ open: Int) -> String { "\(open) waiting" }

    static func byline(_ report: AdminReport, players: Int) -> String {
        "by " + report.target + ", reported by \(players) " + (players == 1 ? "player" : "players")
    }

    static func players(_ report: AdminReport, in rows: [AdminReport]) -> Int {
        guard let target = report.targetId else { return 1 }
        return max(1, Set(rows.filter { (r: AdminReport) -> Bool in r.targetId == target }.map(\.reporter)).count)
    }
}

enum AdminReportAction: String, Sendable {
    case dismiss, hide, warn, suspendChat = "suspend_chat", suspendListing = "suspend_listing", lift

    var done: String {
        switch self {
        case .dismiss: return "Report dismissed."
        case .hide: return "Text hidden."
        case .warn: return "Player warned."
        case .suspendChat: return "Messages paused for 7 days."
        case .suspendListing: return "Listings paused for 7 days."
        case .lift: return "Pause lifted."
        }
    }
}

struct AdminReportsSection: View {
    let model: AdminModel
    @Binding var pending: PendingAction?
    @State private var showClosed = false
    @State private var showCeiling = false
    @State private var chosen: String?
    @State private var lead: [String: String] = [:]
    @State private var suspending: String?

    private var shown: AdminReports? { showClosed ? model.closedReports : model.reports }

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.l) {
            AdminHeading(title: "Reports", note: AdminReportWords.waiting(model.reports?.open ?? 0))
            HStack(spacing: MB.Space.s) {
                MBChip(title: "Open", isSelected: !showClosed) { showClosed = false }
                    .accessibilityIdentifier("admin-reports-open")
                MBChip(title: "Answered", isSelected: showClosed) {
                    showClosed = true
                    Task { await model.loadClosedReports() }
                }
                .accessibilityIdentifier("admin-reports-closed")
            }
            if let rows = shown?.rows {
                if rows.isEmpty {
                    Text(showClosed ? "No answered reports." : "No open reports.")
                        .mbText(.caption, color: MB.inkFaint)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, MB.Space.xl)
                        .accessibilityIdentifier("admin-reports-empty")
                } else {
                    ForEach(rows) { (r: AdminReport) in card(r, rows) }
                }
            } else {
                MBSkeletonCard(kind: .strip)
            }
            ceiling
        }
    }

    private var ceiling: some View {
        AdminCard {
            VStack(alignment: .leading, spacing: MB.Space.s) {
                Button {
                    showCeiling.toggle()
                    if showCeiling { Task { await model.loadCeiling() } }
                } label: {
                    HStack(spacing: MB.Space.s) {
                        Text("Growth at the daily limit").mbText(.cardTitle, color: MB.ink)
                        Spacer(minLength: MB.Space.s)
                        Text("\u{203A}").mbText(.cardTitle, color: MB.inkSoft).rotationEffect(.degrees(showCeiling ? 90 : 0))
                    }
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("admin-ceiling")
                if showCeiling {
                    if let rows = model.ceiling?.rows {
                        if rows.isEmpty {
                            Text("No accounts.").mbText(.caption, color: MB.inkFaint)
                                .accessibilityIdentifier("admin-ceiling-empty")
                        } else {
                            ForEach(rows) { (r: AdminCeilingList.Row) in
                                HStack(spacing: MB.Space.s) {
                                    Text(r.name).mbText(.body, color: MB.ink)
                                    Spacer(minLength: MB.Space.s)
                                    Text("\(r.days) of 7 days").mbText(.caption, color: MB.inkSoft)
                                }
                                .accessibilityElement(children: .combine)
                                .accessibilityIdentifier("admin-ceiling-" + r.id)
                            }
                        }
                    } else {
                        MBSkeletonCard(kind: .strip)
                    }
                }
            }
        }
    }

    private func card(_ r: AdminReport, _ rows: [AdminReport]) -> some View {
        let isOpen: Bool = r.status == "open"
        let isChosen: Bool = isOpen && r.id == (chosen ?? rows.first?.id)
        let text: AdminReport.Written? = r.content.first { (w: AdminReport.Written) -> Bool in w.id == lead[r.id] } ?? r.content.first
        return AdminCard {
            VStack(alignment: .leading, spacing: MB.Space.s) {
                Button { chosen = r.id } label: { summary(r, text, players: AdminReportWords.players(r, in: rows)) }
                    .buttonStyle(.plain)
                    .disabled(!isOpen || isChosen)
                    .accessibilityIdentifier("admin-report-choose-" + r.id)
                if isChosen {
                    otherTexts(r, shown: text)
                    actions(r, text)
                } else if !isOpen {
                    Text("Answered: " + r.action.replacingOccurrences(of: "_", with: " ")).mbText(.caption, color: MB.inkFaint)
                    if r.chatStopped || r.listingStopped { button("Lift pause", .lift, r) }
                }
            }
        }
        .overlay {
            if isChosen { RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous).strokeBorder(MB.brass, lineWidth: MB.Stroke.hair * 2) }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("admin-report-" + r.id)
    }

    private func summary(_ r: AdminReport, _ text: AdminReport.Written?, players: Int) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            HStack(spacing: MB.Space.s) {
                Text(text?.title ?? r.reason).mbText(.caption, color: MB.inkSoft)
                Spacer(minLength: MB.Space.s)
                Text(AdminReportWords.age(Date().timeIntervalSince1970 - r.at)).mbText(.caption, color: r.overdue ? MB.loss : MB.inkSoft)
            }
            Text(text.map { (w: AdminReport.Written) -> String in "\u{201C}" + w.text + "\u{201D}" } ?? r.target)
                .mbText(.name, color: MB.ink).fixedSize(horizontal: false, vertical: true)
            Text(AdminReportWords.byline(r, players: players)).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            Text(r.note.isEmpty ? r.reason : r.reason + ": " + r.note).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .multilineTextAlignment(.leading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private func otherTexts(_ r: AdminReport, shown: AdminReport.Written?) -> some View {
        let others: [AdminReport.Written] = r.content.filter { (w: AdminReport.Written) -> Bool in w.id != shown?.id }
        ForEach(others) { (w: AdminReport.Written) in
            Button { lead[r.id] = w.id } label: {
                HStack(spacing: MB.Space.s) {
                    Text(w.title).mbText(.caption, color: MB.inkSoft)
                    Spacer(minLength: MB.Space.s)
                    Text(w.text).mbText(.caption, color: MB.ink).lineLimit(1)
                }
                .frame(minHeight: MB.Space.touch)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("admin-report-text-" + w.id)
        }
    }

    private func actions(_ r: AdminReport, _ text: AdminReport.Written?) -> some View {
        VStack(spacing: MB.Space.s) {
            HStack(spacing: MB.Space.s) {
                button("Dismiss", .dismiss, r)
                Button { if let text { hide(text, r) } } label: { Text("Hide text").frame(maxWidth: .infinity) }
                    .buttonStyle(MBSecondaryButtonStyle(size: .large))
                    .disabled(text == nil)
                    .accessibilityIdentifier("admin-report-hide-" + r.id)
            }
            HStack(spacing: MB.Space.s) {
                button("Warn player", .warn, r)
                Button { suspending = suspending == r.id ? nil : r.id } label: { Text("Suspend").frame(maxWidth: .infinity) }
                    .buttonStyle(MBNegativeButtonStyle(size: .large))
                    .accessibilityIdentifier("admin-report-suspend-" + r.id)
            }
            if suspending == r.id {
                button("Pause messages 7 days", .suspendChat, r)
                button("Pause listings 7 days", .suspendListing, r)
            }
        }
    }

    private func hide(_ text: AdminReport.Written, _ r: AdminReport) {
        pending = PendingAction(title: "Hide this text?", message: text.text, button: "Hide", destructive: true, alwaysAsk: true) {
            Task { await model.actOnReport(r, .hide, content: text) }
        }
    }

    private func button(_ title: String, _ action: AdminReportAction, _ r: AdminReport) -> some View {
        Button {
            pending = PendingAction(title: title + "?", message: r.target, button: title, destructive: action != .dismiss && action != .lift, alwaysAsk: true) {
                Task { await model.actOnReport(r, action) }
            }
        } label: { Text(title).frame(maxWidth: .infinity) }
            .buttonStyle(MBSecondaryButtonStyle(size: .large))
            .accessibilityIdentifier("admin-report-" + action.rawValue + "-" + r.id)
    }
}
