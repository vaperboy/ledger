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

    var when: String { Date(timeIntervalSince1970: at).formatted(.dateTime.day().month(.abbreviated).hour().minute()) }
    var overdue: Bool { status == "open" && Date().timeIntervalSince1970 - at > 86_400 }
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

    private var shown: AdminReports? { showClosed ? model.closedReports : model.reports }

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.l) {
            AdminHeading(title: "Reports", note: "What players reported, oldest first. Answer within 24 hours.")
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
                    ForEach(rows) { (r: AdminReport) in card(r) }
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

    private func card(_ r: AdminReport) -> some View {
        AdminCard {
            VStack(alignment: .leading, spacing: MB.Space.s) {
                Text(r.target).mbText(.cardTitle, color: MB.ink)
                Text(r.reason + " \u{00B7} from " + r.reporter + " \u{00B7} " + r.when)
                    .mbText(.caption, color: r.overdue ? MB.loss : MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                if !r.note.isEmpty { Text(r.note).mbText(.body, color: MB.ink).fixedSize(horizontal: false, vertical: true) }
                if r.status == "open" {
                    ForEach(r.content) { (w: AdminReport.Written) in written(w, in: r) }
                    actions(r)
                } else {
                    Text("Answered: " + r.action.replacingOccurrences(of: "_", with: " ")).mbText(.caption, color: MB.inkFaint)
                    if r.chatStopped || r.listingStopped { button("Lift pause", .lift, r) }
                }
            }
        }
        .accessibilityIdentifier("admin-report-" + r.id)
    }

    private func written(_ w: AdminReport.Written, in r: AdminReport) -> some View {
        HStack(spacing: MB.Space.s) {
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                Text(w.title).mbText(.caption, color: MB.inkSoft)
                Text(w.text).mbText(.body, color: MB.ink).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: MB.Space.s)
            Button("Hide") {
                pending = PendingAction(title: "Hide this text?", message: w.text, button: "Hide", destructive: true, alwaysAsk: true) {
                    Task { await model.actOnReport(r, .hide, content: w) }
                }
            }
            .buttonStyle(MBSecondaryButtonStyle(size: .small))
            .frame(minHeight: 44)
            .accessibilityLabel("Hide " + w.title)
            .accessibilityIdentifier("admin-report-hide-" + w.id)
        }
    }

    private func actions(_ r: AdminReport) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            button("Dismiss", .dismiss, r)
            button("Warn player", .warn, r)
            button("Pause messages 7 days", .suspendChat, r)
            button("Pause listings 7 days", .suspendListing, r)
        }
    }

    private func button(_ title: String, _ action: AdminReportAction, _ r: AdminReport) -> some View {
        Button(title) {
            pending = PendingAction(title: title + "?", message: r.target, button: title, destructive: action != .dismiss && action != .lift, alwaysAsk: true) {
                Task { await model.actOnReport(r, action) }
            }
        }
        .buttonStyle(MBSecondaryButtonStyle(size: .small))
        .frame(minHeight: 44)
        .accessibilityIdentifier("admin-report-" + action.rawValue + "-" + r.id)
    }
}
