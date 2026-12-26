import SwiftUI
import GameCore
import Countries
import Simulation

extension PayAskWords {
    static func done(_ answer: DecisionAnswered, pay: PayRequest?, engine: GameEngine?) -> String {
        guard let pay, let choice = pay.choices.first(where: { $0.option == answer.option }), let e = engine else { return "Done: " + answer.title + "." }
        let currency: Currency = e.state.company(pay.companyID).map { e.currency(for: $0) } ?? e.homeCurrency
        switch choice.kind {
        case .give: return "Done: " + pay.firstName + " gets " + currency.amount(pay.more) + " more a month."
        case .wait(let weeks): return "Done: you have \(weeks) weeks to answer " + pay.firstName + "."
        case .refuse: return "Done: you said no to " + pay.firstName + "."
        }
    }
}

struct InboxDaysLeft: View {
    let days: Int
    var words = ""
    @Environment(\.mbPalette) private var palette

    var body: some View {
        HStack(spacing: MB.Space.xs) {
            MBIconView(.calendar, size: MB.Icon.s, color: palette.look.accent)
            Text(InboxWords.left(days) + words).mbText(.caption, color: palette.look.accent)
        }
    }
}

struct InboxPersonFace: View {
    let face: MBArtKey?
    let crest: MBArtKey?
    let name: String
    var size: CGFloat = InboxMetrics.disc

    var body: some View {
        SenderMark(face: face, crest: crest, name: name) { InboxGlyphDisc(icon: .person) }
            .frame(width: size, height: size)
    }
}

struct InboxQuestionPage: View {
    let messageID: Int
    let pinned: Bool
    let done: DecisionAnswered?
    let onAnswered: (DecisionAnswered, PayRequest?) -> Void
    let onClose: () -> Void

    @Environment(GameStore.self) private var store

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: MB.Space.l) {
                if let done, done.id == messageID {
                    DecisionResultView(done: done, button: "Back to Inbox", onDone: onClose)
                } else if let e = store.engine, let m = e.state.messages.first(where: { $0.id == messageID }) {
                    question(m, e)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, MB.Space.page)
            .padding(.vertical, MB.Space.m)
        }
    }

    static func shownName(_ answer: NoAnswer, message: Message, pay: PayRequest?) -> NoAnswer {
        guard case .picks(let label) = answer, let pay,
              let choice = pay.choices.first(where: { message.options.indices.contains($0.option) && message.options[$0.option]["l"].string == label }) else { return answer }
        return .picks(PayAskWords.title(choice.kind))
    }

    static func noAnswerWords(days: Int, answer: NoAnswer) -> String {
        let when: String = days <= 0 ? "today" : "in " + (days == 1 ? "1 day" : "\(days) days")
        switch answer {
        case .picks(let label): return "If you do not answer \(when), \u{201C}\(label)\u{201D} is chosen for you."
        case .happens(let line): return "If you do not answer \(when), " + line
        }
    }

    @ViewBuilder private func question(_ m: Message, _ e: GameEngine) -> some View {
        let summary: DecisionCardSummary = DecisionCardSummary.make(m, in: e)
        let pay: PayRequest? = e.payRequest(messageID: m.id)
        let days: Int? = m.expiresWeek.map { max(0, $0 * 7 - (e.state.week * 7 + e.state.day)) }
        VStack(alignment: .leading, spacing: MB.Space.l) {
            sender(m, e, summary: summary, pay: pay, days: days)
            Text(pay.map { $0.firstName + " asks for more pay" } ?? summary.question)
                .mbText(.pageTitle).fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("home-decision-question")
            words(m, e, summary: summary, pay: pay)
            if summary.companyID != 0 { DecisionPicture(companyID: summary.companyID, whose: true) }
            if let pay { figures(pay, e) }
            DecisionChoices(summary: summary, pay: pay,
                            onAnswered: { (d: DecisionAnswered) in onAnswered(d, pay) }, onLeave: onClose)
            if let days, let answer = e.noAnswer(messageID: m.id) {
                Text(e.displayText(Self.noAnswerWords(days: days, answer: Self.shownName(answer, message: m, pay: pay)), companyID: m.companyID))
                    .mbText(.caption, color: MB.inkSoft)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("question-no-answer")
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("decision-panel")
    }

    private func sender(_ m: Message, _ e: GameEngine, summary: DecisionCardSummary, pay: PayRequest?, days: Int?) -> some View {
        let person = pay.flatMap { e.state.people[$0.personID] }
        let face: MBArtKey? = person.flatMap { $0.faceKey }.map { MBArtKey.face($0) } ?? summary.face
        let name: String = pay?.name ?? summary.sender
        let company: String = e.state.company(m.companyID)?.name ?? ""
        let role: String = pay.map { $0.role + (company.isEmpty ? "" : " at " + company) } ?? (summary.role == name ? "" : summary.role)
        let sent: Int = m.week * 7 + (m.arrivedDay ?? 0)
        let today: Int = e.state.week * 7 + e.state.day
        let date: String = sent >= today ? "Today, " + e.date : GameCalendar.dateString(week: sent / 7, dayOffset: sent % 7)
        return HStack(spacing: MB.Space.m) {
            InboxPersonFace(face: face, crest: summary.crest, name: name, size: MB.Space.touch + MB.Space.m)
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                Text(name).mbText(.name).fixedSize(horizontal: false, vertical: true)
                if !role.isEmpty { Text(role).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true) }
                Text(date).mbText(.caption, color: MB.inkSoft)
                if let days { InboxDaysLeft(days: days, words: days > 0 ? " to answer" : "") }
                if pinned { Text("Pinned at the top of the Inbox").mbText(.caption, color: MB.inkSoft) }
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private func words(_ m: Message, _ e: GameEngine, summary: DecisionCardSummary, pay: PayRequest?) -> some View {
        let body: String = e.displayText(m.body, companyID: m.companyID)
        if let manager = pay?.managerName {
            HStack(alignment: .bottom, spacing: MB.Space.s) {
                InboxPersonFace(face: summary.face, crest: nil, name: manager, size: MB.Space.touch - MB.Space.s)
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(manager + ", your manager").mbText(.caption, color: MB.inkSoft)
                    Text("\u{201C}" + body + "\u{201D}").mbText(.body).fixedSize(horizontal: false, vertical: true)
                }
                .padding(MB.Space.m)
                .background(RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous).fill(MBInk(MB.well)))
            }
            .accessibilityElement(children: .combine)
        } else if pay != nil {
            Text("\u{201C}" + body + "\u{201D}").mbText(.body).fixedSize(horizontal: false, vertical: true)
        } else if !summary.facts.isEmpty {
            Text(summary.facts).mbText(.body).fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("home-decision-facts")
        }
    }

    private func figures(_ pay: PayRequest, _ e: GameEngine) -> some View {
        let currency: Currency = e.state.company(pay.companyID).map { e.currency(for: $0) } ?? e.homeCurrency
        return VStack(spacing: 0) {
            DecisionSumRow(label: "Pay now, each month", value: currency.amount(pay.current))
            MBHairline()
            DecisionSumRow(label: "Pay with the raise", value: currency.amount(pay.proposed))
            MBHairline()
            DecisionSumRow(label: "More each month", value: currency.amount(pay.more))
        }
    }
}
