import SwiftUI
import GameCore
import Simulation
import Businesses
import Events
import Employees

extension Message {

    func inboxFace(_ engine: GameEngine?) -> String? {
        guard let engine else { return nil }
        let d: JSONValue = value("data")
        for k in ["sid", "npc", "pid"] where !d[k].isNull {
            if let f = engine.state.people[d[k].int]?.faceKey { return f }
        }
        let name: String = from.split(separator: ",").first.map { String($0).trimmingCharacters(in: .whitespaces) } ?? ""
        guard !name.isEmpty, let co = engine.state.company(companyID), let mid = co.managerID, let m = engine.state.people[mid], m.name == name else { return nil }
        return m.faceKey
    }
}

struct InboxMailRow: View {
    let row: InboxRowSummary
    let onOpen: () -> Void
    let onAnswer: (InboxAnswer) -> Void

    private var urgent: Bool { (row.weeksLeft ?? 2) <= 1 }

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Button { MBHaptics.play(.tick); onOpen() } label: { content }
                .buttonStyle(MBRowButtonStyle())
                .accessibilityIdentifier("inbox-row")
            if !row.answers.isEmpty || row.replyLabel != nil {
                actions.padding(.leading, MBRowMetrics.separatorInset)
            }
        }
        .padding(.horizontal, MB.Space.m)
    }

    private var actions: some View {
        WrapRow(spacing: MB.Space.s) {
            ForEach(row.answers) { (a: InboxAnswer) in answerButton(a) }
            if let reply = row.replyLabel {
                Button(reply) { onOpen() }
                    .buttonStyle(MBSecondaryButtonStyle(size: .compact))
                    .accessibilityIdentifier("inbox-reply")
            }
        }
    }

    @ViewBuilder private func answerButton(_ a: InboxAnswer) -> some View {
        let button = Button(a.title) { onAnswer(a) }.accessibilityIdentifier("inbox-inline-option")
        switch a.role {
        case .positive: button.buttonStyle(MBPrimaryButtonStyle(size: .compact))
        case .refusal: button.buttonStyle(MBNegativeButtonStyle(size: .compact))
        case .postpone: button.buttonStyle(MBPostponeButtonStyle(size: .compact))
        case .neutral: button.buttonStyle(MBSecondaryButtonStyle(size: .compact))
        }
    }

    private var content: some View {
        HStack(alignment: .center, spacing: MB.Space.m) {
            leading.frame(width: MBRowMetrics.slot, height: MBRowMetrics.slot)
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                Text(row.title).mbText(.name, color: row.isUnread ? MB.ink : MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                if !row.caption.isEmpty {
                    Text(row.caption).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: MB.Space.s)
            trailing
        }
        .padding(.vertical, MB.Space.m)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private var leading: some View {
        if let manager = row.manager {
            MBPortrait(manager: manager, lively: false, size: .s, ring: .none)
        } else if row.face != nil {
            MBPortrait(face: row.face, name: row.sender, mood: nil, size: .s, label: row.sender, ring: .none)
        } else {
            MBIconView(row.glyph, size: 18, color: row.isUnread ? MB.ink : MB.inkFaint)
                .frame(width: 36, height: 36)
                .mbWell(radius: 18)
        }
    }

    private var trailing: some View {
        VStack(alignment: .trailing, spacing: MB.Space.xs) {
            Text(row.when).mbText(.caption, color: row.isOpen && !row.expiryText.isEmpty ? (urgent ? MB.loss : MB.caution) : MB.inkFaint).fixedSize()
            if row.isUnread { MBNewDot() }
            if row.isPinned { MBIconView(.pin, size: 12, color: MB.inkFaint) }
        }
        .layoutPriority(1)
    }
}

struct InboxGroupRow: View {
    let group: InboxRowGroup
    let onOpen: () -> Void

    var body: some View {
        Button { MBHaptics.play(.tick); onOpen() } label: {
            HStack(alignment: .center, spacing: MB.Space.m) {
                MBIconView(group.rows.first?.glyph ?? .newspaper, size: 18, color: MB.ink)
                    .frame(width: 36, height: 36)
                    .mbWell(radius: 18)
                Text(group.label + ", \(group.rows.count)").mbText(.name, color: MB.ink).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: MB.Space.s)
                MBIconView(.chevron, size: 14, color: MB.inkFaint)
            }
            .padding(.vertical, MB.Space.m)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
            .accessibilityElement(children: .combine)
        }
        .buttonStyle(MBRowButtonStyle())
        .accessibilityIdentifier("inbox-group")
        .padding(.horizontal, MB.Space.m)
    }
}

struct MessageDetail: View {
    @Environment(GameStore.self) private var store
    let row: InboxRowSummary
    let onPin: () -> Void

    private var link: (title: String, run: () -> Void)? {
        guard let e = store.engine, let m = e.state.inbox.first(where: { $0.id == row.id }), let target = InboxLayout.target(m, in: e.state) else { return nil }
        guard case .app(let key) = target else { return nil }
        if key == "profile" { return ("Open your profile", { store.openProfile() }) }
        guard let phone = PhoneLink(key: key), phone.app.visibility(e) == .open else { return nil }
        return ("Open " + phone.title, { store.open(phone) })
    }

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.l) {
            HStack(spacing: MB.Space.m) {
                if let manager = row.manager {
                    MBPortrait(manager: manager, size: .m)
                } else if row.face != nil {
                    MBPortrait(face: row.face, name: row.sender, mood: nil, size: .m, label: row.sender, ring: .none)
                } else {
                    MBIconView(row.glyph, size: 22, color: MB.ink).frame(width: 48, height: 48).mbWell(radius: 24)
                }
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(row.sender).mbText(.name, color: MB.ink)
                    Text(row.onBehalf.isEmpty ? row.age : row.age + " \u{00B7} from " + row.onBehalf).mbText(.caption, color: MB.inkFaint)
                }
                Spacer(minLength: 0)
                MBRoundButton(icon: row.isPinned ? .unpin : .pin, label: row.isPinned ? "Unpin" : "Pin", action: onPin)
            }
            .accessibilityElement(children: .contain)
            VStack(alignment: .leading, spacing: MB.Space.s) {
                Text(row.fullTitle).mbText(.cardTitle, color: MB.ink).fixedSize(horizontal: false, vertical: true)
                Text(row.body).mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                if !row.outcome.isEmpty { Text(row.outcome).mbText(.caption, color: MB.inkFaint).fixedSize(horizontal: false, vertical: true) }
                if !row.handledBy.isEmpty { Text("Handled by " + row.handledBy).mbText(.caption, color: MB.brass) }
            }
            if let link {
                Button(link.title) { link.run() }.buttonStyle(MBSecondaryButtonStyle(size: .compact))
            }
            if row.isUnread && !row.isOpen {
                Button("Mark read") { store.markRead(row.id) }.buttonStyle(MBQuietButtonStyle())
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
