import SwiftUI
import Simulation

/// The event rotation: the set on sale now and next, and a set forced on this account to test it.
struct AdminEventsSection: View {
    let model: AdminModel
    @Binding var pending: PendingAction?

    private let P: OutsidePalette = AdminKit.P

    var body: some View {
        if let ev = model.console?.events {
            VStack(alignment: .leading, spacing: Theme.Space.xl) {
                VStack(alignment: .leading, spacing: Theme.Space.s) {
                    AdminHeading(title: "Rotation", note: "Every player sees the same event; it changes on its own.")
                    AdminCard {
                        VStack(spacing: 0) {
                            AdminRow(title: "Now", value: ev.title(ev.current))
                            Hairline()
                            AdminRow(title: "Next", detail: "From " + Date(timeIntervalSince1970: ev.nextAt).formatted(date: .abbreviated, time: .shortened), value: ev.title(ev.next))
                            if let forced = ev.forced {
                                Hairline()
                                AdminRow(title: "On your account", detail: "Forced for testing; nobody else sees it", value: ev.title(forced), valueTint: P.accent)
                            }
                        }
                    }
                    if ev.forced != nil {
                        Button("Back to the rotation") {
                            MBHaptics.play(.tick)
                            Task { await model.forceEvent(nil, name: "") }
                        }
                        .buttonStyle(SecondaryButtonStyle(fullWidth: true))
                        .disabled(model.busy)
                        .accessibilityIdentifier("admin-event-unforce")
                    }
                }
                VStack(alignment: .leading, spacing: Theme.Space.s) {
                    AdminHeading(title: "Force a set", note: "Shows that event's boxes in your Store, and rolls them, on this account only.")
                    AdminCard {
                        VStack(spacing: 0) {
                            ForEach(Array(ev.sets.enumerated()), id: \.element.id) { (i: Int, s: AdminEvents.EventSetRow) in
                                if i > 0 { Hairline() }
                                Button {
                                    MBHaptics.play(.tick)
                                    pending = PendingAction.online(title: "Force " + s.title + "?", effect: "your Store shows the " + s.title + " event until you go back to the rotation. Other players are not affected. It is logged.",
                                                                   button: "Force", tone: .info, icon: "calendar") {
                                        Task { await model.forceEvent(s.id, name: s.title) }
                                    }
                                } label: {
                                    AdminRow(title: s.title, detail: s.id == ev.current ? "On sale now" : (s.id == ev.next ? "Next" : ""),
                                             value: s.id == ev.forced ? "On" : "\u{203A}", valueTint: s.id == ev.forced ? P.accent : P.inkFaint)
                                }
                                .buttonStyle(PressableStyle())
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

/// Test tools on this account only, and the one-off clean-up of fake players.
struct AdminToolsSection: View {
    let model: AdminModel
    @Binding var pending: PendingAction?
    @EnvironmentObject private var store: GameStore
    @Environment(OnlineSession.self) private var online
    @State private var gold = "1000"
    @State private var level = 10
    @State private var removing = false

    private let P: OutsidePalette = AdminKit.P

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.xl) {
            VStack(alignment: .leading, spacing: Theme.Space.s) {
                AdminHeading(title: "Your account", note: "These change only this account. Each use is logged.")
                AdminCard {
                    VStack(alignment: .leading, spacing: Theme.Space.m) {
                        HStack(spacing: Theme.Space.s) {
                            AdminField(title: "Gold", text: $gold, number: true, id: "admin-self-gold")
                            Button("Add gold") {
                                MBHaptics.play(.tick)
                                let n: Int = AdminKit.number(gold) ?? 0
                                Task { await model.selfTool("gold", amount: n, done: StoreText.gold(n) + " added to your account.") }
                            }
                            .buttonStyle(PrimaryButtonStyle(size: .compact))
                            .disabled(model.busy || !(1...1_000_000).contains(AdminKit.number(gold) ?? 0))
                            .accessibilityIdentifier("admin-self-add-gold")
                        }
                        Hairline()
                        tool("Unlock everything", "Every cosmetic, a full wallet and every level gate open.", id: "unlock") {
                            Task {
                                if await model.selfTool("unlock_all", amount: nil, done: "Everything is unlocked on your account.") { store.applyAdminLevels(true) }
                            }
                        }
                        Hairline()
                        tool("Reset today", "Today's missions, mission gold, ads, free money, login day and offer purchases start again.", id: "daily") {
                            Task {
                                if await model.selfTool("reset_daily", amount: nil, done: "Today starts again on your account.") { store.adminResetDailyMissions() }
                            }
                        }
                        Hairline()
                        tool("Reset the shelf", "Today's shelf items can be bought again.", id: "shelf") {
                            Task { await model.selfTool("reset_shelf", amount: nil, done: "Today's shelf can be bought again.") }
                        }
                        Hairline()
                        HStack(spacing: Theme.Space.s) {
                            Stepper(value: $level, in: 1...100) { Text("Level \(level)").textStyle(.body, tint: P.ink) }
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
                            .buttonStyle(PrimaryButtonStyle(size: .compact))
                            .disabled(model.busy || store.engine == nil)
                            .accessibilityIdentifier("admin-self-set-level")
                        }
                    }
                }
            }
            VStack(alignment: .leading, spacing: Theme.Space.s) {
                AdminHeading(title: "Fake players", note: "Computer-made players fill supplier lists, rankings and the world until real players join.")
                Button {
                    MBHaptics.play(.tick)
                    pending = PendingAction.online(
                        title: "Remove all fake players?",
                        effect: "every computer-made player disappears from supplier lists, rankings and the world for everyone, and their supply deals end. Real players stay. This cannot be undone.",
                        button: "Remove fake players", risk: "Supplier lists may look emptier until more real players join.", destructive: true, tone: .danger, icon: "person.2.slash") {
                        removeFakePlayers()
                    }
                } label: {
                    HStack(spacing: Theme.Space.s) {
                        if removing { ProgressView().tint(P.loss) }
                        Text(FakePlayers.removed ? "Fake players removed" : "Remove all fake players").font(.system(size: 17, weight: .semibold))
                    }
                    .foregroundStyle(P.loss)
                    .frame(maxWidth: .infinity, minHeight: 54)
                    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(P.loss.opacity(FakePlayers.removed ? 0.3 : 0.8), lineWidth: 1))
                }
                .buttonStyle(PressableStyle())
                .disabled(removing || FakePlayers.removed)
                .accessibilityIdentifier("admin-remove-fakes")
            }
        }
    }

    private func tool(_ title: String, _ detail: String, id: String, _ run: @escaping () -> Void) -> some View {
        HStack(spacing: Theme.Space.s) {
            AdminRow(title: title, detail: detail)
            Button("Run") {
                MBHaptics.play(.tick)
                pending = PendingAction.online(title: title + "?", effect: String(detail.prefix(1)).lowercased() + String(detail.dropFirst()) + " This changes only your account.",
                                               button: title, tone: .warning, icon: "wrench.and.screwdriver") { run() }
            }
            .buttonStyle(SecondaryButtonStyle(size: .compact))
            .disabled(model.busy)
            .accessibilityIdentifier("admin-self-" + id)
        }
    }

    private func removeFakePlayers() {
        removing = true
        Task {
            do {
                try await online.service.adminRemoveFakePlayers(reason: "Remove fake players")
                FakePlayers.removed = true
                _ = store.act { $0.removeFakePlayers() }
                model.saved = "Fake players are gone from supplier lists, rankings and the world."
                model.failure = nil
            } catch {
                model.failure = (error as? LocalizedError)?.errorDescription ?? "That did not work. Try again."
            }
            removing = false
        }
    }
}

/// Every administrator change, newest first; nothing in it can be edited or removed.
struct AdminLogSection: View {
    let model: AdminModel

    private let P: OutsidePalette = AdminKit.P

    var body: some View {
        let rows: [AuditEntry] = model.audit
        VStack(alignment: .leading, spacing: Theme.Space.m) {
            AdminHeading(title: "Audit log", note: "Every change an administrator makes is written here and can never be edited or removed.")
            if rows.isEmpty {
                AdminCard { Text("No entries yet.").textStyle(.body, tint: P.inkSoft) }
            } else {
                AdminCard {
                    VStack(spacing: 0) {
                        ForEach(Array(rows.enumerated()), id: \.element.id) { (i: Int, e: AuditEntry) in
                            if i > 0 { Hairline() }
                            row(e)
                        }
                    }
                }
                if !model.noOlder {
                    Button { MBHaptics.play(.tick); Task { await model.loadOlder() } } label: {
                        Text("Load older entries").textStyle(.body, tint: P.accent, weight: .medium).frame(maxWidth: .infinity, minHeight: 46)
                    }
                    .buttonStyle(PressableStyle()).disabled(model.busy)
                    .accessibilityIdentifier("admin-log-older")
                }
            }
        }
    }

    private func row(_ e: AuditEntry) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline) {
                Text(e.title).textStyle(.body, tint: P.ink, weight: .semibold)
                Spacer(minLength: Theme.Space.s)
                Text(e.at.formatted(date: .abbreviated, time: .shortened)).textStyle(.caption, tint: P.inkFaint)
            }
            Text(e.actor + (e.target.isEmpty ? "" : " \u{00B7} " + e.target)).textStyle(.caption, tint: P.inkSoft)
            if e.before != nil || e.after != nil {
                Text((e.before ?? "none") + "  \u{2192}  " + (e.after ?? "none")).font(.system(.caption, design: .monospaced)).foregroundStyle(P.accent)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if !e.reason.isEmpty { Text("\u{201C}" + e.reason + "\u{201D}").textStyle(.caption, tint: P.inkSoft).fixedSize(horizontal: false, vertical: true) }
        }
        .padding(.vertical, Theme.Space.s)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}
