import SwiftUI
import Simulation

struct AdminEventsSection: View {
    let model: AdminModel
    @Binding var pending: PendingAction?

    @Environment(\.mbAccent) private var accent

    var body: some View {
        if let ev = model.console?.events {
            VStack(alignment: .leading, spacing: MB.Space.xl) {
                VStack(alignment: .leading, spacing: MB.Space.s) {
                    AdminHeading(title: "Rotation", note: "Every player sees the same event; it changes on its own.")
                    AdminCard {
                        VStack(spacing: 0) {
                            AdminRow(title: "Now", value: ev.title(ev.current))
                            MBHairline()
                            AdminRow(title: "Next", detail: "From " + Date(timeIntervalSince1970: ev.nextAt).formatted(date: .abbreviated, time: .shortened), value: ev.title(ev.next))
                            if let forced = ev.forced {
                                MBHairline()
                                AdminRow(title: "On your account", detail: "Forced for testing; nobody else sees it", value: ev.title(forced), valueTint: accent.color)
                            }
                        }
                    }
                    if ev.forced != nil {
                        Button("Back to the rotation") {
                            MBHaptics.play(.tick)
                            Task { await model.forceEvent(nil, name: "") }
                        }
                        .buttonStyle(MBSecondaryButtonStyle(size: .small))
                        .disabled(model.busy)
                        .accessibilityIdentifier("admin-event-unforce")
                    }
                }
                VStack(alignment: .leading, spacing: MB.Space.s) {
                    AdminHeading(title: "Force a set", note: "Shows that event's boxes in your Store, and rolls them, on this account only.")
                    AdminCard {
                        VStack(spacing: 0) {
                            ForEach(Array(ev.sets.enumerated()), id: \.element.id) { (i: Int, s: AdminEvents.EventSetRow) in
                                if i > 0 { MBHairline() }
                                Button {
                                    MBHaptics.play(.tick)
                                    pending = PendingAction.online(title: "Force " + s.title + "?", effect: "your Store shows the " + s.title + " event until you go back to the rotation. Other players are not affected. It is logged.",
                                                                   button: "Force", tone: .info, icon: "calendar") {
                                        Task { await model.forceEvent(s.id, name: s.title) }
                                    }
                                } label: {
                                    AdminRow(title: s.title, detail: s.id == ev.current ? "On sale now" : (s.id == ev.next ? "Next" : ""),
                                             value: s.id == ev.forced ? "On" : "\u{203A}", valueTint: s.id == ev.forced ? accent.color : MB.inkFaint)
                                }
                                .buttonStyle(MBRowButtonStyle())
                                .disabled(model.busy || s.id == ev.forced)
                                .accessibilityIdentifier("admin-event-" + s.id)
                            }
                        }
                    }
                }
            }
        }
    }
}

extension AdminEvents.EventSetRow: Identifiable {}

struct AdminToolsSection: View {
    let model: AdminModel
    @Binding var pending: PendingAction?
    @Environment(GameStore.self) private var store
    @State private var gold = "1000"
    @State private var level = 10

    @Environment(\.mbAccent) private var accent

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.xl) {
            VStack(alignment: .leading, spacing: MB.Space.s) {
                AdminHeading(title: "Your account", note: "These change only this account. Each use is logged.")
                AdminCard {
                    VStack(alignment: .leading, spacing: MB.Space.m) {
                        HStack(spacing: MB.Space.s) {
                            AdminField(title: "Gold", text: $gold, number: true, id: "admin-self-gold")
                            Button("Add gold") {
                                MBHaptics.play(.tick)
                                let n: Int = AdminKit.number(gold) ?? 0
                                Task { await model.selfTool("gold", amount: n, done: StoreText.gold(n) + " added to your account.") }
                            }
                            .buttonStyle(MBPrimaryButtonStyle(size: .regular))
                            .disabled(model.busy || !(1...1_000_000).contains(AdminKit.number(gold) ?? 0))
                            .accessibilityIdentifier("admin-self-add-gold")
                        }
                        MBHairline()
                        tool("Unlock everything", "Every cosmetic, a full wallet and every level gate open.", id: "unlock") {
                            Task {
                                if await model.selfTool("unlock_all", amount: nil, done: "Everything is unlocked on your account.") { store.applyAdminLevels(true) }
                            }
                        }
                        MBHairline()
                        tool("Reset today", "Today's missions, mission gold, ads, free money, login day and offer purchases start again.", id: "daily") {
                            Task {
                                if await model.selfTool("reset_daily", amount: nil, done: "Today starts again on your account.") { store.adminResetDailyMissions() }
                            }
                        }
                        MBHairline()
                        AdminSplit {
                            Text("Level \(level)").mbText(.body, color: MB.ink)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            MBStepper(value: Binding<Double>(get: { Double(level) }, set: { (v: Double) in level = Int(v) }), range: 1...100, label: "Level")
                                .accessibilityIdentifier("admin-self-level")
                            Button("Set") {
                                MBHaptics.play(.tick)
                                let l: Int = level
                                pending = PendingAction.online(title: "Set level \(l)?", effect: "this save starts level \(l) with no XP into it, and level gold counts again from there.",
                                                               button: "Set level", tone: .warning, icon: "chart.bar") {
                                    Task {
                                        if await model.selfTool("level", amount: l, done: "This save is at level \(l).") { store.adminSetLevel(l) }
                                    }
                                }
                            }
                            .buttonStyle(MBPrimaryButtonStyle(size: .regular))
                            .disabled(model.busy || store.engine == nil)
                            .accessibilityIdentifier("admin-self-set-level")
                        }
                    }
                }
            }
        }
    }

    private func tool(_ title: String, _ detail: String, id: String, _ run: @escaping () -> Void) -> some View {
        AdminSplit {
            AdminRow(title: title, detail: detail)
            Button("Run") {
                MBHaptics.play(.tick)
                pending = PendingAction.online(title: title + "?", effect: String(detail.prefix(1)).lowercased() + String(detail.dropFirst()) + " This changes only your account.",
                                               button: title, tone: .warning, icon: "wrench.and.screwdriver") { run() }
            }
            .buttonStyle(MBSecondaryButtonStyle(size: .small))
            .disabled(model.busy)
            .accessibilityIdentifier("admin-self-" + id)
        }
    }

}

struct AdminLogSection: View {
    enum Kind: String, CaseIterable, Identifiable {
        case all = "All", city = "City", money = "Money", players = "Players"
        var id: String { rawValue }

        func keeps(_ action: String) -> Bool {
            switch self {
            case .all: return true
            case .city: return action.hasPrefix("city_")
            case .money: return ["store_price", "offer_limit", "gift_created", "player_grant", "tester_reward"].contains(action)
            case .players: return action.hasPrefix("report_") || ["player_grant", "admin_granted", "computer_player_pause", "computer_players_pause_all", "tester_reward"].contains(action)
            }
        }
    }

    let model: AdminModel
    @State private var kind: Kind = .all

    var body: some View {
        let rows: [AuditEntry] = model.audit.filter { (e: AuditEntry) -> Bool in kind.keeps(e.action) }
        VStack(alignment: .leading, spacing: MB.Space.m) {
            MBSegmented(selection: $kind, items: Kind.allCases, title: { (k: Kind) -> String in k.rawValue }, label: "Kind of action",
                        identifier: { (k: Kind) -> String in "admin-log-" + k.rawValue.lowercased() })
            if rows.isEmpty {
                AdminCard { Text("No entries yet.").mbText(.body, color: MB.inkSoft) }
            } else {
                ForEach(days(rows), id: \.day) { (group: (day: Date, rows: [AuditEntry])) in
                    Text(dayTitle(group.day)).mbText(.caption, color: MB.brass)
                    VStack(spacing: 0) {
                        ForEach(Array(group.rows.enumerated()), id: \.element.id) { (i: Int, e: AuditEntry) in
                            if i > 0 { MBHairline() }
                            row(e)
                        }
                    }
                }
            }
            if !model.audit.isEmpty, !model.noOlder {
                Button("Load older entries") { Task { await model.loadOlder() } }
                    .buttonStyle(MBQuietButtonStyle())
                    .disabled(model.busy)
                    .accessibilityIdentifier("admin-log-older")
            }
        }
    }

    private func days(_ rows: [AuditEntry]) -> [(day: Date, rows: [AuditEntry])] {
        let grouped = Dictionary(grouping: rows) { (e: AuditEntry) -> Date in Calendar.current.startOfDay(for: e.at) }
        return grouped.keys.sorted(by: >).map { (day: Date) in (day: day, rows: grouped[day] ?? []) }
    }

    private func dayTitle(_ day: Date) -> String {
        if Calendar.current.isDateInToday(day) { return "TODAY" }
        if Calendar.current.isDateInYesterday(day) { return "YESTERDAY" }
        return day.formatted(.dateTime.day().month(.wide)).uppercased()
    }

    private func row(_ e: AuditEntry) -> some View {
        AdminLogLine(entry: e, full: true)
    }
}

struct AdminLogLine: View {
    let entry: AuditEntry
    var full: Bool = false
    @Environment(\.dynamicTypeSize) private var type

    private var time: String {
        full || Calendar.current.isDateInToday(entry.at) ? entry.at.formatted(date: .omitted, time: .shortened) : entry.at.formatted(.dateTime.day().month(.abbreviated))
    }

    var body: some View {
        let layout: AnyLayout = type.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: MB.Space.xs))
                                                         : AnyLayout(HStackLayout(alignment: .top, spacing: MB.Space.m))
        layout {
            Text(time).mbText(.caption)
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                Text(entry.title).mbText(.caption, color: MB.ink)
                Text("by " + entry.actor + (entry.target.isEmpty ? "" : " \u{00B7} " + entry.target)).mbText(.caption)
                if full { detail }
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, MB.Space.s)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private var detail: some View {
        if entry.before != nil || entry.after != nil {
            Text((entry.before ?? "none") + "  \u{2192}  " + (entry.after ?? "none")).mbText(.smallFigure, color: MB.brass)
        }
        if !entry.reason.isEmpty { Text("\u{201C}" + entry.reason + "\u{201D}").mbText(.caption) }
    }
}
