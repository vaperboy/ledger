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
    var onDetail: () -> Void = {}
    var onAnswer: ((Int) -> Void)? = nil

    private var urgent: Bool { (row.weeksLeft ?? 2) <= 1 }

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Button { MBHaptics.play(.tick); onOpen() } label: { content }
                .buttonStyle(MBRowButtonStyle())
                .simultaneousGesture(LongPressGesture(minimumDuration: 0.5).onEnded { _ in onDetail() })
                .accessibilityIdentifier("inbox-row")
            if let onAnswer, !row.dueOptions.isEmpty {
                VStack(spacing: MB.Space.s) {
                    ForEach(Array(row.dueOptions.enumerated()), id: \.offset) { (p: (offset: Int, element: String)) in
                        Button(p.element) { onAnswer(p.offset) }
                            .buttonStyle(MBSecondaryButtonStyle(size: .small))
                            .accessibilityIdentifier("inbox-inline-option")
                    }
                }
                .padding(.leading, MBRowMetrics.separatorInset)
            }
        }
        .padding(.horizontal, MB.Space.m)
    }

    private var content: some View {
        HStack(alignment: .top, spacing: MB.Space.m) {
            leading.frame(width: MBRowMetrics.slot, height: MBRowMetrics.slot)
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                Text(row.title).mbText(.name, color: row.isUnread ? MB.ink : MB.inkSoft).lineLimit(2)
                Text(row.consequence).mbText(.caption, color: MB.inkSoft).lineLimit(2)
                if row.isGuided { Text("Read next").mbText(.caption, color: MB.brass).lineLimit(1) }
                if !row.handledBy.isEmpty { Text("Handled by " + row.handledBy).mbText(.caption, color: MB.brass).lineLimit(1) }
                if row.hasReport { Text("Read the report").mbText(.caption, color: MB.brass).lineLimit(1) }
            }
            Spacer(minLength: MB.Space.s)
            trailing
        }
        .padding(.vertical, MB.Space.m)
        .padding(.leading, row.isGuided ? MB.Space.s : 0)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .leading) {
            if row.isGuided { Capsule().fill(MB.brass.opacity(0.7)).frame(width: 3).accessibilityHidden(true) }
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private var leading: some View {
        if let manager = row.manager {
            MBPortrait(manager: manager, lively: false, size: .s, ring: row.expiry.map { MBPortrait.Ring.thinning($0) } ?? .none)
        } else if row.face != nil {
            MBPortrait(face: row.face, name: row.sender, mood: nil, size: .s, label: row.sender, ring: row.expiry.map { MBPortrait.Ring.thinning($0) } ?? .none)
        } else {
            MBIconView(row.glyph, size: 18, color: row.isUnread ? MB.ink : MB.inkFaint)
                .frame(width: 36, height: 36)
                .mbWell(radius: 18)
        }
    }

    private var trailing: some View {
        VStack(alignment: .trailing, spacing: MB.Space.xs) {
            if row.isOpen, !row.expiryText.isEmpty {
                Text(row.expiryText).mbText(.micro, color: urgent ? MB.loss : MB.caution).lineLimit(1).fixedSize()
            } else if row.isUnread {
                MBNewDot()
            }
            if row.isPinned { MBIconView(.pin, size: 12, color: MB.inkFaint) }
            if row.talkID != nil {
                MBStatusPill(text: row.status == .needsAnswer ? "Needs decision" : "Resolved", state: row.status == .needsAnswer ? .tight : .closed)
            }
        }
    }
}

struct MessageDetail: View {
    @Environment(GameStore.self) private var store
    let row: InboxRowSummary
    let onPin: () -> Void

    private var link: (title: String, run: () -> Void)? {
        guard let e = store.engine, let m = e.state.inbox.first(where: { $0.id == row.id }), let target = InboxLayout.target(m, in: e.state) else { return nil }
        switch target {
        case .company(let id, let key):
            let name: String = e.state.company(id)?.name ?? "the company"
            return ("Open " + name, { openCompany(id, key) })
        case .app(let key):
            if key == "profile" { return ("Open your profile", { store.openProfile() }) }
            guard let target = PhoneLink(key: key), target.app.visibility(e) == .open else { return nil }
            return ("Open " + target.title, { store.open(target) })
        }
    }

    private func openCompany(_ id: Int, _ key: String) {
        switch key {
        case "staff": store.openCompany(id, section: .staff)
        case "properties": store.openCompany(id, section: .properties)
        case "sales": store.openCompany(id, section: .salesMarket)
        case "finances": store.openCompany(id, section: .finances)
        case "club": store.openCompany(id, section: .club)
        default: store.openCompany(id)
        }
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
                    Text(row.sender).mbText(.name, color: MB.ink).lineLimit(1)
                    Text(row.age).mbText(.caption, color: MB.inkFaint)
                }
                Spacer(minLength: 0)
                MBRoundButton(icon: row.isPinned ? .unpin : .pin, label: row.isPinned ? "Unpin" : "Pin", action: onPin)
            }
            .accessibilityElement(children: .contain)
            VStack(alignment: .leading, spacing: MB.Space.s) {
                Text(row.title).mbText(.cardTitle, color: MB.ink).fixedSize(horizontal: false, vertical: true)
                Text(row.body).mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                if !row.outcome.isEmpty { Text(row.outcome).mbText(.caption, color: MB.inkFaint).fixedSize(horizontal: false, vertical: true) }
                if !row.handledBy.isEmpty { Text("Handled by " + row.handledBy).mbText(.caption, color: MB.brass) }
            }
            if let link {
                Button(link.title) { link.run() }.buttonStyle(MBSecondaryButtonStyle(size: .regular))
            }
            if row.isUnread && !row.isOpen {
                Button("Mark read") { store.markRead(row.id) }.buttonStyle(MBQuietButtonStyle())
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
