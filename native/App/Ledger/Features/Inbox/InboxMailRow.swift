import SwiftUI
import Countries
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
    var picture: MBArtKey? = nil

    var body: some View {
        VStack(spacing: MB.Space.m) {
            HStack(alignment: .top, spacing: InboxMetrics.gap) {
                if let picture {
                    SenderMark(face: nil, crest: picture, name: title) { InboxGlyphDisc(icon: icon) }
                } else {
                    InboxGlyphDisc(icon: icon)
                }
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

struct InboxPairDisc<First: View, Second: View>: View {
    @ViewBuilder let first: () -> First
    @ViewBuilder let second: () -> Second

    private static var scale: CGFloat { 0.72 }

    var body: some View {
        ZStack {
            first()
                .frame(width: InboxMetrics.disc, height: InboxMetrics.disc)
                .scaleEffect(Self.scale, anchor: .topLeading)
            second()
                .frame(width: InboxMetrics.disc, height: InboxMetrics.disc)
                .scaleEffect(Self.scale, anchor: .bottomTrailing)
        }
        .frame(width: InboxMetrics.disc, height: InboxMetrics.disc)
        .accessibilityHidden(true)
    }
}

private struct InboxSummedRow<Disc: View>: View {
    let title: String
    let line: String
    let time: String?
    let timeIcon: MBIcon
    let identifier: String
    let onOpen: () -> Void
    @ViewBuilder let disc: () -> Disc

    var body: some View {
        VStack(spacing: MB.Space.s) {
            Button { MBHaptics.play(.tick); onOpen() } label: {
                HStack(alignment: .top, spacing: InboxMetrics.gap) {
                    disc()
                    VStack(alignment: .leading, spacing: MB.Space.xxs) {
                        ViewThatFits(in: .horizontal) {
                            HStack(alignment: .firstTextBaseline, spacing: MB.Space.s) {
                                Text(title).mbText(.name)
                                Spacer(minLength: MB.Space.s)
                                when
                            }
                            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                                Text(title).mbText(.name).fixedSize(horizontal: false, vertical: true)
                                when
                            }
                        }
                        Text(line).mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(.top, MB.Space.m)
                .frame(maxWidth: .infinity, alignment: .leading)
                .multilineTextAlignment(.leading)
                .contentShape(Rectangle())
                .accessibilityElement(children: .combine)
            }
            .buttonStyle(MBRowButtonStyle())
            .accessibilityIdentifier(identifier)
            InboxSeparator().padding(.leading, InboxMetrics.disc + InboxMetrics.gap)
        }
    }

    @ViewBuilder private var when: some View {
        if let time {
            HStack(spacing: MB.Space.xs) {
                MBIconView(timeIcon, size: MB.Icon.s, color: MB.brass)
                Text(time).mbText(.caption, color: MB.brass)
            }
            .fixedSize()
        }
    }
}

struct InboxGroupRow: View {
    let group: InboxRowGroup
    let onOpen: () -> Void

    var body: some View {
        InboxSummedRow(title: "\(group.label), \(group.rows.count)", line: InboxWords.group(group.label, count: group.rows.count) + ".",
                       time: group.daysLeft.map { InboxWords.left($0) }, timeIcon: .calendar, identifier: "inbox-group", onOpen: onOpen) {
            if group.rows.count > 1 {
                InboxPairDisc(first: { InboxSenderDisc(row: group.rows[0]) }, second: { InboxSenderDisc(row: group.rows[1]) })
            } else {
                InboxGlyphDisc(icon: group.rows.first?.glyph ?? .newspaper)
            }
        }
    }
}

struct InboxOffersRow: View {
    let offers: [PrivateOffer]
    let money: (Double) -> String
    let onOpen: () -> Void

    var body: some View {
        let live: [PrivateOffer] = offers.filter(\.isLive)
        let urgent: PrivateOffer? = PrivateOfferWords.urgent(offers)
        let title: String = urgent.map { PrivateOfferWords.rowTitle(count: live.count, first: $0.otherName) } ?? "Private offers"
        let line: String = urgent.map { (o: PrivateOffer) -> String in
            PrivateOfferWords.sentence(o, amount: money(o.amount), counter: o.counter.map { money($0) })
        } ?? (offers.count == 1 ? "1 finished offer." : "\(offers.count) finished offers.")
        InboxSummedRow(title: title, line: line,
                       time: urgent.flatMap { $0.status == "agreed" ? nil : PrivateOfferWords.daysLeft($0.daysLeft) },
                       timeIcon: .clock, identifier: "inbox-offers", onOpen: onOpen) {
            if live.count > 1 {
                InboxPairDisc(first: { TeamInitials(name: live[0].otherName, size: InboxMetrics.disc) },
                              second: { TeamInitials(name: live[1].otherName, size: InboxMetrics.disc) })
            } else if let urgent {
                TeamInitials(name: urgent.otherName, size: InboxMetrics.disc)
            } else {
                InboxGlyphDisc(icon: .inbox)
            }
        }
    }
}

struct MessageDetail: View {
    @Environment(GameStore.self) private var store
    @Environment(\.popupClose) private var popupClose
    let row: InboxRowSummary
    let onAnswer: (InboxAnswer) -> Void
    let leave: () -> Void
    @Environment(\.mbPalette) private var palette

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

    private var message: Message? { store.engine?.state.messages.first { $0.id == row.id } }

    private var card: DecisionCardSummary? {
        guard row.isDecisionCard, let e = store.engine, let m = message else { return nil }
        return DecisionCardSummary.make(m, in: e)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: MB.Space.l) {
                sender
                Text(row.fullTitle).mbText(.pageTitle).fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                if !row.isOpen && !row.outcome.isEmpty {
                    Text(row.outcome).mbText(.bodyStrong, color: MB.gain).fixedSize(horizontal: false, vertical: true)
                }
                Text(row.body).mbText(.body).fixedSize(horizontal: false, vertical: true)
                if !row.handledBy.isEmpty {
                    Text("Handled by " + row.handledBy).mbText(.bodyStrong, color: MB.brass)
                        .fixedSize(horizontal: false, vertical: true)
                }
                taxBill
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, MB.Space.page)
            .padding(.vertical, MB.Space.m)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) { dock }
    }

    private var sender: some View {
        HStack(spacing: MB.Space.m) {
            InboxSenderDisc(row: row)
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                Text(row.sender).mbText(.name).fixedSize(horizontal: false, vertical: true)
                Text([row.date, row.age].filter { !$0.isEmpty }.joined(separator: " \u{00B7} ")).mbText(.caption, color: MB.inkSoft)
                if row.isOpen, let days = row.daysLeft {
                    Text(InboxWords.left(days) + " to answer").mbText(.caption, color: MB.brass)
                }
                if row.isPinned { Text("Pinned at the top of the Inbox").mbText(.caption, color: MB.brass) }
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private var taxBill: some View {
        if let e = store.engine, message?.actionID == TaxBills.noticeAction, let due = TaxBills.record(e.state).dueDay, TaxBills.billDue(e.state) > 0 {
            let today: Int = e.state.week * 7 + e.state.day
            let date: GameCalendar.Date = GameCalendar.date(week: e.state.week, dayOffset: e.state.day + due - today)
            let owed: Double = TaxBills.billDue(e.state)
            let currency: Currency = e.homeCurrency
            VStack(alignment: .leading, spacing: MB.Space.m) {
                HStack(spacing: MB.Space.l) {
                    VStack(spacing: MB.Space.xxs) {
                        Text(GameCalendar.monthNames[date.month]).mbText(.bodyStrong, color: MB.brass)
                        Text("\(date.day)").mbText(.dashFigure)
                        Text(Self.weekdays[date.weekday]).mbText(.caption, color: MB.inkSoft)
                    }
                    .padding(MB.Space.m)
                    .background(RoundedRectangle(cornerRadius: MB.Radius.control, style: .continuous).fill(palette.look.raised))
                    VStack(alignment: .leading, spacing: MB.Space.xxs) {
                        Text(Self.dueWords(due - today)).mbText(.momentTitle)
                        Text(e.state.cash >= owed ? "You have enough money to pay it now." : "You do not have enough money to pay all of it yet.")
                            .mbText(.caption, color: MB.inkSoft)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                }
                .padding(MB.Space.l)
                .background(RoundedRectangle(cornerRadius: palette.look.radii.photo, style: .continuous).fill(palette.look.accent.opacity(0.09)))
                figure("To pay", currency.amount(owed))
                figure("In the bank", currency.amount(e.state.cash))
                if e.state.cash >= owed { figure("Left after paying", currency.amount(e.state.cash - owed)) }
            }
        }
    }

    private static let weekdays: [String] = ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"]

    static func dueWords(_ days: Int) -> String {
        if days < 0 { return "Late" }
        if days == 0 { return "Due today" }
        return days == 1 ? "1 day left" : "\(days) days left"
    }

    private func figure(_ label: String, _ value: String) -> some View {
        VStack(spacing: MB.Space.m) {
            HStack(alignment: .firstTextBaseline, spacing: MB.Space.s) {
                Text(label).mbText(.body, color: MB.inkSoft)
                Spacer(minLength: MB.Space.s)
                Text(value).mbText(.name)
            }
            MBHairline()
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private var dock: some View {
        VStack(spacing: MB.Space.s) {
            if let card {
                DecisionAnswerDock(summary: card)
            } else if row.isOpen && !row.answers.isEmpty {
                HStack(spacing: MB.Space.s) {
                    ForEach(row.answers) { (a: InboxAnswer) in
                        Button { onAnswer(a) } label: { Text(a.title).frame(maxWidth: .infinity) }
                            .buttonStyle(MBSecondaryButtonStyle(size: .regular))
                    }
                }
            }
            if let link {
                Button { Self.follow({ popupClose?(); link.run() }, leaving: leave) } label: { Text(link.title).frame(maxWidth: .infinity) }
                    .buttonStyle(MBPrimaryButtonStyle(size: .large))
                if row.isUnread && !row.isOpen {
                    Button("Mark as read") { store.markRead(row.id) }.buttonStyle(MBQuietButtonStyle())
                }
            } else if row.isUnread && !row.isOpen {
                Button { store.markRead(row.id) } label: { Text("Mark as read").frame(maxWidth: .infinity) }
                    .buttonStyle(MBPrimaryButtonStyle(size: .large))
            }
        }
        .padding(.horizontal, MB.Space.page)
        .padding(.vertical, MB.Space.s)
    }
}
