import SwiftUI

struct AdminRulesSection: View {
    let model: AdminModel
    @Binding var pending: PendingAction?

    @Environment(\.mbAccent) private var accent
    @Environment(\.mbMotion) private var motion
    @State private var editing: String?
    @State private var draft: Double = 0
    @State private var reason = ""

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.xl) {
            ForEach(RuleGroup.allCases, id: \.self) { (g: RuleGroup) in
                let rows: [WorldRule] = model.rules.filter { $0.group == g }
                if !rows.isEmpty {
                    VStack(alignment: .leading, spacing: MB.Space.s) {
                        HStack(spacing: MB.Space.s) {
                            MBGlyphView(glyph: g.glyph, size: MB.Icon.s, tint: accent.color)
                            Text(g.title).mbText(.overline, color: accent.color)
                        }
                        Text(g.blurb).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                        AdminCard {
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
                MBRoundButton(icon: .minus, label: "Lower", size: 40) { draft = quantised(draft - r.step, r) }.disabled(value <= r.minimum + 1e-9)
                Text(r.text(value)).mbText(.bigFigure).foregroundStyle(changed ? accent.color : MB.ink)
                    .frame(maxWidth: .infinity)
                MBRoundButton(icon: .plus, label: "Raise", size: 40) { draft = quantised(draft + r.step, r) }.disabled(value >= r.maximum - 1e-9)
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
                        Task {
                            if await model.setRule(r, to: value, reason: why) {
                                editing = nil
                                reason = ""
                            }
                        }
                    }
                }
                .buttonStyle(MBPrimaryButtonStyle(size: .regular))
                .disabled(!changed || !reasonOK || model.busy)
                .accessibilityIdentifier("admin-apply")
            }
        }
        .padding(.bottom, MB.Space.s)
    }

    private func quantised(_ v: Double, _ r: WorldRule) -> Double {
        let clamped: Double = min(max(v, r.minimum), r.maximum)
        return (clamped * 10_000).rounded() / 10_000
    }
}

struct AdminQueueSection: View {
    let model: AdminModel
    @Binding var pending: PendingAction?

    @State private var reasons: [String: String] = [:]

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            MBInfoLine("Proposed changes wait here until you confirm them.", title: "Pending changes",
                     full: "Changes a president proposed and election results wait here. Nothing takes effect until you confirm it, and you cannot decide a change you proposed yourself.", tint: MB.inkSoft)
            if model.confirmations.isEmpty {
                AdminCard {
                    HStack(spacing: MB.Space.m) {
                        MBGlyphView(glyph: MBGlyph.check, size: MB.Icon.l, tint: MB.gain)
                        Text("Nothing is waiting.").mbText(.cardTitle, color: MB.ink)
                    }
                }
            }
            ForEach(model.confirmations) { (c: PendingConfirmation) in card(c) }
        }
    }

    private func card(_ c: PendingConfirmation) -> some View {
        let text: String = reasons[c.id] ?? ""
        let reasonOK: Bool = text.trimmingCharacters(in: .whitespacesAndNewlines).count >= 3
        return AdminCard {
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
                AdminField(title: "Reason (needed to reject)", text: Binding(get: { reasons[c.id] ?? "" }, set: { reasons[c.id] = $0 }), id: "admin-decision-reason")
                HStack(spacing: MB.Space.s) {
                    Button("Reject") {
                        pending = PendingAction.online(
                            title: "Reject this change?",
                            effect: "\(c.summary.lowercased()) is rejected for \(c.country): " + c.kind.onReject + " Your reason is recorded in the audit log.",
                            button: "Reject", destructive: true, tone: .danger, icon: "xmark.circle") { decide(c, approve: false, reason: text) }
                    }
                    .buttonStyle(MBNegativeButtonStyle(size: .regular))
                    .disabled(!reasonOK || model.busy)
                    .accessibilityIdentifier("admin-reject")
                    Button("Confirm") {
                        pending = PendingAction.online(
                            title: "Confirm this change?",
                            effect: "\(c.summary.lowercased()) is confirmed for \(c.country): " + c.kind.onConfirm + " This is recorded in the audit log.",
                            button: "Confirm", tone: .success, icon: "checkmark.circle") { decide(c, approve: true, reason: text) }
                    }
                    .buttonStyle(MBPrimaryButtonStyle(size: .regular))
                    .disabled(model.busy)
                    .accessibilityIdentifier("admin-confirm")
                }
            }
        }
    }

    private func decide(_ c: PendingConfirmation, approve: Bool, reason: String) {
        Task {
            if await model.decide(c, approve: approve, reason: reason.trimmingCharacters(in: .whitespacesAndNewlines)) { reasons[c.id] = nil }
        }
    }
}
