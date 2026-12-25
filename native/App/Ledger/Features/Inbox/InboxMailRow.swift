import SwiftUI
import GameCore
import Finance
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
        guard !name.isEmpty else { return nil }
        if let co = engine.state.company(companyID), let mid = co.managerID, let m = engine.state.people[mid], m.name == name { return m.faceKey }
        if let known = engine.state.people.filter({ $0.value.name == name }).min(by: { $0.key < $1.key })?.value.faceKey { return known }
        guard actionID == DailyOrders.action else { return nil }
        let seed: Int = name.unicodeScalars.reduce(0) { (total: Int, scalar: Unicode.Scalar) -> Int in (total &* 31 &+ Int(scalar.value)) % 1_000_003 }
        let country: String = engine.state.company(companyID)?.countryCode ?? "GB"
        let traits: FaceTraits = FaceTraits.of(id: seed, name: name, age: 34, countryCode: country)
        return FaceCatalog.pick(traits, style: .casual, isTaken: { (_: FaceKey) -> Bool in false })?.string
    }

    func senderCrest(_ engine: GameEngine?) -> MBArtKey? {
        guard let engine, companyID != 0, let company = engine.state.company(companyID)?.name, from.hasPrefix(company) else { return nil }
        let id: String = engine.companyLogoID(companyID: companyID)
        return id.isEmpty ? nil : .cell(sheet: "logos", cell: id)
    }
}

extension InboxRowSummary {
    var iconTint: Color {
        switch tone {
        case .bad: return MB.loss
        case .warn: return MB.caution
        default: return MB.brass
        }
    }
}

enum InboxMetrics {
    static let disc: CGFloat = 44
    static let gap: CGFloat = 12
}

struct InboxGlyphDisc: View {
    let icon: MBIcon

    var body: some View {
        MBIconView(icon, size: MB.Icon.l + MB.Space.xs, color: MB.glint)
            .frame(width: InboxMetrics.disc, height: InboxMetrics.disc)
            .background(Circle().fill(icon.senderFill))
            .accessibilityHidden(true)
    }
}

struct InboxSenderDisc: View {
    let row: InboxRowSummary

    var body: some View {
        SenderMark(face: row.face, crest: row.crest, name: row.sender) {
            if row.glyph == .bank {
                MBAppIcon(app: .bank, size: InboxMetrics.disc)
            } else {
                InboxGlyphDisc(icon: row.glyph)
            }
        }
    }
}

private struct InboxSeparator: View {
    @Environment(\.mbPalette) private var palette

    var body: some View {
        Rectangle().fill(palette.hair).frame(height: MB.Stroke.hair)
    }
}

struct InboxLineRow: View {
    let icon: MBIcon
    let title: String
    let caption: String
    var isNew = false
    var chevron = false

    var body: some View {
        VStack(spacing: MB.Space.m) {
            HStack(alignment: .top, spacing: InboxMetrics.gap) {
                InboxGlyphDisc(icon: icon)
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(title).mbText(.name).fixedSize(horizontal: false, vertical: true)
                    Text(caption).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: MB.Space.s)
                if isNew { MBNewDot() }
                if chevron { MBIconView(.chevron, size: MB.Icon.s, color: MB.inkSoft) }
            }
            InboxSeparator().padding(.leading, InboxMetrics.disc + InboxMetrics.gap)
        }
        .padding(.top, MB.Space.m)
        .frame(maxWidth: .infinity, alignment: .leading)
        .multilineTextAlignment(.leading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

struct InboxMailRow: View {
    @Environment(\.dynamicTypeSize) private var type
    let row: InboxRowSummary
    let onOpen: () -> Void
    let onAnswer: (InboxAnswer) -> Void

    private var urgent: Bool { (row.weeksLeft ?? 2) <= 1 }

    private var whenColor: Color {
        if row.isOpen && !row.expiryText.isEmpty { return urgent ? MB.loss : MB.caution }
        return row.isUnread ? MB.brass : MB.inkSoft
    }

    private var sender: String { row.sender.isEmpty ? row.title : row.sender }

    private var indent: CGFloat { type.isAccessibilitySize ? 0 : InboxMetrics.disc + InboxMetrics.gap }

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Button { MBHaptics.play(.tick); onOpen() } label: { content }
                .buttonStyle(MBRowButtonStyle())
                .accessibilityIdentifier("inbox-row")
            if !row.answers.isEmpty {
                actions.padding(.leading, indent)
            }
            InboxSeparator().padding(.leading, indent)
        }
    }

    private var actions: some View {
        WrapRow(spacing: MB.Space.s) {
            ForEach(row.answers) { (a: InboxAnswer) in answerButton(a) }
        }
    }

    private func answerButton(_ a: InboxAnswer) -> some View {
        InboxChip(title: a.title, identifier: "inbox-inline-option") { onAnswer(a) }
    }

    private var content: some View {
        HStack(alignment: .top, spacing: InboxMetrics.gap) {
            InboxSenderDisc(row: row)
                .frame(width: InboxMetrics.disc, height: InboxMetrics.disc)
            words
        }
        .padding(.top, MB.Space.m)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private var head: some View {
        if type.isAccessibilitySize {
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                senderText
                whenText
            }
        } else {
            HStack(alignment: .firstTextBaseline, spacing: MB.Space.s) {
                senderText
                Spacer(minLength: MB.Space.s)
                whenText.layoutPriority(1)
            }
        }
    }

    private var senderText: some View {
        Text(sender).mbText(row.isUnread ? .name : .bodyStrong).fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder private var whenText: some View {
        if let days = row.daysLeft, row.isOpen {
            HStack(spacing: MB.Space.xs) {
                MBIconView(.calendar, size: MB.Icon.s, color: MB.brass)
                Text(InboxWords.left(days)).mbText(.caption, color: MB.brass)
            }
            .fixedSize()
        } else {
            Text(row.when).mbText(.caption, color: whenColor).fixedSize()
        }
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: MB.Space.xxs) {
            head
            HStack(alignment: .top, spacing: MB.Space.s) {
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    if !row.sender.isEmpty {
                        Text(row.title).mbText(.body, color: row.isUnread ? MB.ink : MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                    }
                    if !row.caption.isEmpty {
                        Text(row.caption).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                    }
                }
                Spacer(minLength: 0)
                if row.isPinned { MBIconView(.pin, size: MB.Icon.s, color: MB.inkSoft) }
                if row.isUnread { MBNewDot() }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct InboxGroupRow: View {
    let group: InboxRowGroup
    let onOpen: () -> Void

    var body: some View {
        VStack(spacing: MB.Space.s) {
            Button { MBHaptics.play(.tick); onOpen() } label: {
                HStack(alignment: .center, spacing: InboxMetrics.gap) {
                    InboxGlyphDisc(icon: group.rows.first?.glyph ?? .newspaper)
                    Text(group.label + ", \(group.rows.count)").mbText(.name).fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: MB.Space.s)
                    MBIconView(.chevron, size: MB.Icon.s, color: MB.inkSoft)
                }
                .padding(.top, MB.Space.m)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
                .accessibilityElement(children: .combine)
            }
            .buttonStyle(MBRowButtonStyle())
            .accessibilityIdentifier("inbox-group")
            InboxSeparator().padding(.leading, InboxMetrics.disc + InboxMetrics.gap)
        }
    }
}

struct MessageDetail: View {
    @Environment(GameStore.self) private var store
    @Environment(\.popupClose) private var popupClose
    let row: InboxRowSummary
    let onPin: () -> Void
    let leave: () -> Void

    private var link: (title: String, run: () -> Void)? {
        guard let e = store.engine, let m = e.state.messages.first(where: { $0.id == row.id }) else { return nil }
        if m.actionID == TaxBills.noticeAction { return ("Pay in Bank", { store.openBank(tab: .tax) }) }
        if m.from == "City" && m.title.localizedCaseInsensitiveContains("contest") { return ("See the contest", { store.push(.cityLife(.contest(id: nil))) }) }
        guard let target = InboxLayout.target(m, in: e.state) else { return nil }
        guard case .app(let key) = target else { return nil }
        if key == "profile" { return ("Open your profile", { store.openProfile() }) }
        guard let phone = PhoneLink(key: key), phone.app.visibility(e) == .open else { return nil }
        return ("Open " + phone.title, { store.open(phone) })
    }

    static func follow(_ run: () -> Void, leaving leave: () -> Void) {
        leave()
        run()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            HStack(spacing: MB.Space.m) {
                InboxSenderDisc(row: row)
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(row.sender).mbText(.name, color: MB.ink).lineLimit(2)
                    Text([row.date, row.age].filter { !$0.isEmpty }.joined(separator: " \u{00B7} ")).mbText(.caption, color: MB.inkSoft)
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
                Button { Self.follow({ popupClose?(); link.run() }, leaving: leave) } label: { Text(link.title).frame(maxWidth: .infinity) }.buttonStyle(MBSecondaryButtonStyle(size: .regular))
            }
            if row.isUnread && !row.isOpen {
                Button("Mark read") { store.markRead(row.id) }.buttonStyle(MBQuietButtonStyle())
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
