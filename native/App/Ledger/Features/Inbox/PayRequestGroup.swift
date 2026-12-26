import SwiftUI
import GameCore
import Countries
import Simulation

struct PayRequestGroup: View {
    let rows: [InboxRowSummary]
    let done: String
    let onOpen: (InboxRowSummary) -> Void
    let onAnswered: (DecisionAnswered, PayRequest?) -> Void
    let onLeave: () -> Void

    @Environment(GameStore.self) private var store
    @Environment(\.mbPalette) private var palette
    @State private var chosen: Int?

    private var expanded: InboxRowSummary? { rows.first { $0.id == chosen } ?? rows.first }

    static func headline(_ requests: [PayRequest?], done: Bool) -> String {
        let count: Int = requests.count
        if done, let first = requests.first, let pay = first { return "Now " + pay.firstName + " asks for more pay" }
        if count == 1 { return requests[0].map { $0.firstName + " asks for more pay" } ?? "1 person asks you something" }
        return requests.allSatisfy { $0 != nil } ? "\(count) people ask for more pay" : "\(count) people ask you something"
    }

    private func requests(_ e: GameEngine) -> [PayRequest?] {
        ([expanded].compactMap { $0 } + rows.filter { $0.id != expanded?.id }).map { e.payRequest(messageID: $0.id) }
    }

    private func total(_ e: GameEngine) -> String? {
        let all: [PayRequest] = requests(e).compactMap { $0 }
        guard all.count == rows.count, all.count > 1 else { return nil }
        let sum: Double = all.reduce(0) { $0 + $1.more }
        return "Yes to " + (all.count == 2 ? "both" : "all") + " costs " + e.homeCurrency.amount(sum) + " more a month."
    }

    var body: some View {
        if let e = store.engine, let first = expanded {
            VStack(alignment: .leading, spacing: MB.Space.m) {
                faces(e)
                Text(Self.headline(requests(e), done: !done.isEmpty))
                    .mbText(.pageTitle).fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                if !done.isEmpty {
                    Text(done).mbText(.bodyStrong, color: MB.gain).fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("pay-done")
                } else if let line = total(e) {
                    Text(line).mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                }
                card(first, e)
                ForEach(rows.filter { $0.id != first.id }) { (r: InboxRowSummary) in folded(r, e) }
                if rows.count == 1 {
                    Text("After this answer you are back in the Inbox.")
                        .mbText(.caption, color: MB.inkSoft)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func face(_ r: InboxRowSummary, _ e: GameEngine, size: CGFloat = InboxMetrics.disc) -> some View {
        let person = e.payRequest(messageID: r.id).flatMap { e.state.people[$0.personID] }
        return InboxPersonFace(face: person.flatMap { $0.faceKey }.map { MBArtKey.face($0) } ?? r.face, crest: r.crest, name: person?.name ?? r.sender, size: size)
    }

    private func faces(_ e: GameEngine) -> some View {
        HStack(spacing: -MB.Space.m) {
            ForEach(rows.prefix(3)) { (r: InboxRowSummary) in face(r, e, size: MB.Space.touch + MB.Space.s) }
        }
        .accessibilityHidden(true)
    }

    private func company(_ r: InboxRowSummary, _ e: GameEngine) -> String {
        e.state.messages.first { $0.id == r.id }.flatMap { e.state.company($0.companyID)?.name } ?? ""
    }

    @ViewBuilder private func card(_ r: InboxRowSummary, _ e: GameEngine) -> some View {
        if let m = e.state.messages.first(where: { $0.id == r.id }) {
            let summary: DecisionCardSummary = DecisionCardSummary.make(m, in: e)
            let pay: PayRequest? = e.payRequest(messageID: r.id)
            let body: String = e.displayText(m.body, companyID: m.companyID)
            VStack(alignment: .leading, spacing: MB.Space.m) {
                HStack(spacing: MB.Space.m) {
                    face(r, e)
                    VStack(alignment: .leading, spacing: MB.Space.xxs) {
                        Text([pay?.name ?? summary.sender, company(r, e)].filter { !$0.isEmpty }.joined(separator: ", "))
                            .mbText(.name).fixedSize(horizontal: false, vertical: true)
                        if let days = r.daysLeft { InboxDaysLeft(days: days) }
                    }
                    Spacer(minLength: 0)
                }
                .accessibilityElement(children: .combine)
                Text((pay?.managerName.map { $0 + ", your manager, says: " } ?? "") + "\u{201C}" + body + "\u{201D}")
                    .mbText(.body).fixedSize(horizontal: false, vertical: true)
                DecisionChoices(summary: summary, pay: pay, onAnswered: { onAnswered($0, pay) }, onLeave: onLeave)
                Button("Open the message") { onOpen(r) }
                    .buttonStyle(MBQuietButtonStyle(textOnly: true))
                    .frame(maxWidth: .infinity, minHeight: MB.Space.touch)
                    .accessibilityIdentifier("pay-open-message")
            }
            .padding(MB.Space.l)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous).fill(palette.look.accent.opacity(0.07)))
            .id(r.id)
        }
    }

    private func folded(_ r: InboxRowSummary, _ e: GameEngine) -> some View {
        let pay: PayRequest? = e.payRequest(messageID: r.id)
        let currency: Currency = pay.flatMap { e.state.company($0.companyID) }.map { e.currency(for: $0) } ?? e.homeCurrency
        let line: String = pay.map { company(r, e) + ". Asks for " + currency.amount($0.more) + " more a month." } ?? r.title
        return Button {
            MBHaptics.play(.tick)
            withAnimation(MBMotion.enter) { chosen = r.id }
        } label: {
            HStack(alignment: .top, spacing: MB.Space.m) {
                face(r, e)
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(pay?.name ?? r.sender).mbText(.name).fixedSize(horizontal: false, vertical: true)
                    if let days = r.daysLeft { InboxDaysLeft(days: days) }
                    Text(line).mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                MBIconView(.chevron, size: MB.Icon.s, color: MB.inkSoft).rotationEffect(.degrees(90))
            }
            .multilineTextAlignment(.leading)
            .contentShape(Rectangle())
            .accessibilityElement(children: .combine)
        }
        .buttonStyle(MBRowButtonStyle())
        .accessibilityIdentifier("pay-folded")
    }
}
