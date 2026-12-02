import SwiftUI

struct AdminScreen: View {
    @Environment(OnlineSession.self) private var online
    @Environment(\.mbMotion) private var motion

    private enum Tab: String, CaseIterable { case rules = "Rules", queue = "Queue" }

    @State private var tab: Tab = .rules
    @State private var snap: AdminSnapshot?
    @State private var failure: String?
    @State private var saved: String?
    @State private var loading = false
    @State private var busy = false
    @State private var editing: String?
    @State private var draft: Double = 0
    @State private var reason = ""
    @State private var decisionReasons: [String: String] = [:]
    @State private var pending: PendingAction?

    private let accent: MBAccent = PhoneApp.admin.mbAccent

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: MB.Space.l) {
                if !online.isAdmin {
                    locked
                } else {
                    strip
                    tabs
                    if let failure { banner(failure, tint: MB.loss) }
                    if let saved { banner(saved, tint: MB.gain) }
                    if snap == nil {
                        if loading {
                            MBSkeletonCard(kind: .strip)
                        } else {
                            Text("Nothing loaded yet.").mbText(.caption, color: MB.inkFaint)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, MB.Space.xl)
                        }
                    } else {
                        switch tab {
                        case .rules: rulesTab
                        case .queue: queueTab
                        }
                    }
                }
            }
            .environment(\.mbButtonLoading, busy)
            .padding(.horizontal, MB.Space.page).padding(.top, MB.Space.s).padding(.bottom, MB.Space.xxl)
            .frame(maxWidth: 640).frame(maxWidth: .infinity)
        }
        .scrollIndicators(.hidden).noSidewaysDrag()
        .refreshable { await load() }
        .mbScreen(title: "World rules", subtitle: "Every change is logged with your name", accent: accent)
        .mbConfirm($pending)
        .task { if online.isAdmin { await load() } }
        .accessibilityIdentifier("admin-screen")
    }

    private var locked: some View {
        panel {
            HStack(spacing: MB.Space.m) {
                MBGlyphView(glyph: MBGlyph.lock, size: MB.Icon.l, tint: MB.inkFaint)
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text("Administrators only").mbText(.cardTitle, color: MB.ink)
                    Text("The server does not list this account as an administrator.").mbText(.caption, color: MB.inkSoft)
                }
            }
        }
    }

    private var strip: some View {
        let rules: [WorldRule] = snap?.rules ?? []
        let changed: Int = rules.filter { !$0.isDefault }.count
        return HStack(spacing: 0) {
            stat("\(changed)", "rules off default", tint: changed > 0 ? accent.color : MB.ink)
            Rectangle().fill(MB.hair).frame(width: MB.Stroke.hair, height: MB.Space.xl)
            stat("\(snap?.confirmations.count ?? 0)", "waiting", tint: (snap?.confirmations.isEmpty ?? true) ? MB.ink : MB.brassHi)
        }
        .mbCard()
        .accessibilityElement(children: .combine)
    }

    private func stat(_ value: String, _ label: String, tint: Color) -> some View {
        VStack(spacing: MB.Space.xxs) {
            Text(value).mbText(.bigFigure, color: tint)
            Text(label).mbText(.caption, color: MB.inkFaint)
        }
        .frame(maxWidth: .infinity)
    }

    private var tabs: some View {
        MBSegmented(
            selection: Binding(
                get: { tab },
                set: { (t: Tab) in withAnimation(MBMotion.resolved(.enter, motion)) { tab = t } }),
            items: Tab.allCases,
            title: { (t: Tab) -> String in
                t.rawValue + (t == .queue && !(snap?.confirmations.isEmpty ?? true) ? " \u{00B7} \(snap?.confirmations.count ?? 0)" : "")
            },
            style: .tabs,
            label: "View",
            identifier: { (t: Tab) -> String in "admin-tab-" + t.rawValue.lowercased() })
    }

    private func panel<C: View>(@ViewBuilder _ content: () -> C) -> some View {
        content()
            .frame(maxWidth: .infinity, alignment: .leading)
            .mbCard()
    }

    private func banner(_ text: String, tint: Color) -> some View {
        Text(text).mbText(.caption, color: tint).fixedSize(horizontal: false, vertical: true)
            .padding(MB.Space.m).frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: MB.Radius.control, style: .continuous).fill(tint.opacity(0.12)))
            .accessibilityAddTraits(.updatesFrequently)
    }

    private var rulesTab: some View {
        VStack(alignment: .leading, spacing: MB.Space.xl) {
            ForEach(RuleGroup.allCases, id: \.self) { (g: RuleGroup) in
                let rows: [WorldRule] = (snap?.rules ?? []).filter { $0.group == g }
                if !rows.isEmpty {
                    VStack(alignment: .leading, spacing: MB.Space.s) {
                        HStack(spacing: MB.Space.s) {
                            MBGlyphView(glyph: g.glyph, size: MB.Icon.s, tint: accent.color)
                            Text(g.title).mbText(.overline, color: accent.color)
                        }
                        Text(g.blurb).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                        panel {
                            VStack(spacing: 0) {
                                ForEach(Array(rows.enumerated()), id: \.element.id) { (i: Int, r: WorldRule) in
                                    if i > 0 { Rectangle().fill(MB.hair).frame(height: MB.Stroke.hair) }
                                    ruleRow(r)
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    private func ruleRow(_ r: WorldRule) -> some View {
        let open: Bool = editing == r.key
        return VStack(alignment: .leading, spacing: MB.Space.m) {
            Button {
                MBHaptics.play(.tick)
                withAnimation(MBMotion.resolved(.enter, motion)) {
                    if open { editing = nil } else { editing = r.key; draft = r.value; reason = "" }
                }
            } label: {
                HStack(spacing: MB.Space.m) {
                    VStack(alignment: .leading, spacing: MB.Space.xxs) {
                        Text(r.label).mbText(.body, color: MB.ink).fixedSize(horizontal: false, vertical: true)
                        Text(r.isDefault ? "Default" : "Default was " + r.text(r.defaultValue)).mbText(.caption, color: r.isDefault ? MB.inkFaint : accent.color)
                    }
                    Spacer(minLength: MB.Space.s)
                    Text(r.valueText).mbText(.rowFigure).foregroundStyle(MB.ink)
                    MBGlyphView(glyph: MBGlyph.chevron, size: MB.Icon.s, tint: MB.inkFaint).rotationEffect(.degrees(open ? 90 : 0))
                }
                .padding(.vertical, MB.Space.s).frame(minHeight: MB.Space.row)
                .contentShape(Rectangle())
            }
            .buttonStyle(MBRowButtonStyle())
            .accessibilityValue(r.valueText)
            .accessibilityHint(open ? "Close the editor" : "Edit this rule")
            .accessibilityIdentifier("admin-rule-" + r.key)

            if open { editor(r).transition(motion.reduceMotion ? .opacity : .opacity.combined(with: .move(edge: .top))) }
        }
    }

    private func editor(_ r: WorldRule) -> some View {
        let value: Double = quantised(draft, r)
        let changed: Bool = abs(value - r.value) > 1e-9
        let reasonOK: Bool = reason.trimmingCharacters(in: .whitespacesAndNewlines).count >= 3
        return VStack(alignment: .leading, spacing: MB.Space.m) {
            HStack(spacing: MB.Space.m) {
                nudge(.minus, "Lower") { draft = quantised(draft - r.step, r) }.disabled(value <= r.minimum + 1e-9)
                Text(r.text(value)).mbText(.bigFigure).foregroundStyle(changed ? accent.color : MB.ink)
                    .frame(maxWidth: .infinity)
                nudge(.plus, "Raise") { draft = quantised(draft + r.step, r) }.disabled(value >= r.maximum - 1e-9)
            }
            MBSlider(value: $draft, range: r.minimum...r.maximum, step: r.step, marks: [], label: r.label)
                .accessibilityValue(r.text(value))
            HStack {
                Text("Fixed limits").mbText(.caption, color: MB.inkFaint)
                Spacer()
                Text(r.rangeText).mbText(.caption, color: MB.inkSoft)
            }
            AdminField(title: "Reason for the change (needed)", text: $reason, id: "admin-reason")
            HStack(spacing: MB.Space.s) {
                Button("Use default") { draft = r.defaultValue }
                    .buttonStyle(MBSecondaryButtonStyle(size: .small))
                    .disabled(abs(value - r.defaultValue) < 1e-9)
                Button("Apply change") {
                    let why: String = reason.trimmingCharacters(in: .whitespacesAndNewlines)
                    pending = PendingAction.online(
                        title: "Change this rule?",
                        effect: "\(r.label.lowercased()) changes from \(r.valueText) to \(r.text(value)) for every player straight away. The change and your reason are written to the audit log, and only another change can reverse it.",
                        button: "Apply change", risk: "Players see the new rule at once.", tone: .warning, icon: "slider.horizontal.3") {
                        apply(r, value: value, reason: why)
                    }
                }
                .buttonStyle(MBPrimaryButtonStyle(size: .regular))
                .disabled(!changed || !reasonOK || busy)
                .accessibilityIdentifier("admin-apply")
            }
        }
        .padding(.bottom, MB.Space.s)
    }

    private func nudge(_ icon: MBIcon, _ label: String, _ action: @escaping () -> Void) -> some View {
        MBRoundButton(icon: icon, label: label, size: 40, action: action)
    }

    private func quantised(_ v: Double, _ r: WorldRule) -> Double {
        let clamped: Double = min(max(v, r.minimum), r.maximum)
        return (clamped * 10_000).rounded() / 10_000
    }

    private var queueTab: some View {
        let items: [PendingConfirmation] = snap?.confirmations ?? []
        return VStack(alignment: .leading, spacing: MB.Space.m) {
            MBInfoLine("Proposed changes wait here until you confirm them.", title: "Pending changes",
                     full: "Changes a president proposed and election results wait here. Nothing takes effect until you confirm it, and you cannot decide a change you proposed yourself.", tint: MB.inkSoft)
            if items.isEmpty {
                panel {
                    HStack(spacing: MB.Space.m) {
                        MBGlyphView(glyph: MBGlyph.check, size: MB.Icon.l, tint: MB.gain)
                        Text("Nothing is waiting.").mbText(.cardTitle, color: MB.ink)
                    }
                }
            }
            ForEach(items) { (c: PendingConfirmation) in confirmationCard(c) }
        }
    }

    private func confirmationCard(_ c: PendingConfirmation) -> some View {
        let text: String = decisionReasons[c.id] ?? ""
        let reasonOK: Bool = text.trimmingCharacters(in: .whitespacesAndNewlines).count >= 3
        return panel {
            VStack(alignment: .leading, spacing: MB.Space.m) {
                HStack(spacing: MB.Space.s) {
                    Text(c.kind.title).mbText(.overline, color: MB.brassHi)
                        .padding(.horizontal, MB.Space.s).padding(.vertical, MB.Space.xs)
                        .background(Capsule().fill(MB.brassHi.opacity(0.14)))
                    Text(c.country).mbText(.caption, color: MB.inkSoft)
                    Spacer(minLength: 0)
                    Text(c.at.formatted(.relative(presentation: .named))).mbText(.caption, color: MB.inkFaint)
                }
                Text(c.summary).mbText(.cardTitle, color: MB.ink).fixedSize(horizontal: false, vertical: true)
                Text("Proposed by " + c.proposer).mbText(.caption, color: MB.inkSoft)
                AdminField(title: "Reason (needed to reject)", text: Binding(get: { decisionReasons[c.id] ?? "" }, set: { decisionReasons[c.id] = $0 }), id: "admin-decision-reason")
                HStack(spacing: MB.Space.s) {
                    Button("Reject") {
                        pending = PendingAction.online(
                            title: "Reject this change?",
                            effect: "\(c.summary.lowercased()) is rejected for \(c.country): " + c.kind.onReject + " Your reason is recorded in the audit log.",
                            button: "Reject", destructive: true, tone: .danger, icon: "xmark.circle") { decide(c, approve: false, reason: text) }
                    }
                    .buttonStyle(MBNegativeButtonStyle(size: .regular))
                    .disabled(!reasonOK || busy)
                    .accessibilityIdentifier("admin-reject")
                    Button("Confirm") {
                        pending = PendingAction.online(
                            title: "Confirm this change?",
                            effect: "\(c.summary.lowercased()) is confirmed for \(c.country): " + c.kind.onConfirm + " This is recorded in the audit log.",
                            button: "Confirm", tone: .success, icon: "checkmark.circle") { decide(c, approve: true, reason: text) }
                    }
                    .buttonStyle(MBPrimaryButtonStyle(size: .regular))
                    .disabled(busy)
                    .accessibilityIdentifier("admin-confirm")
                }
            }
        }
    }

    private func load() async {
        guard online.isAdmin else { return }
        loading = true
        defer { loading = false }
        do {
            snap = try await online.service.adminSnapshot()
            failure = nil
        } catch {
            failure = (error as? LocalizedError)?.errorDescription ?? "Could not load the administration data."
            if case OnlineError.notAdmin = error { await online.refreshStatus() }
        }
    }

    private func apply(_ r: WorldRule, value: Double, reason why: String) {
        busy = true
        Task {
            do {
                try await online.service.adminSetRule(key: r.key, value: value, reason: why)
                editing = nil
                reason = ""
                saved = "\(r.label) is now \(r.text(value))."
                failure = nil
                await load()
            } catch {
                saved = nil
                failure = (error as? LocalizedError)?.errorDescription ?? "The change was not saved."
            }
            busy = false
        }
    }

    private func decide(_ c: PendingConfirmation, approve: Bool, reason why: String) {
        busy = true
        Task {
            do {
                try await online.service.adminDecide(id: c.id, approve: approve, reason: why.trimmingCharacters(in: .whitespacesAndNewlines))
                decisionReasons[c.id] = nil
                saved = approve ? "Confirmed: \(c.summary)." : "Rejected: \(c.summary)."
                failure = nil
                await load()
            } catch {
                saved = nil
                failure = (error as? LocalizedError)?.errorDescription ?? "The decision was not saved."
            }
            busy = false
        }
    }
}
