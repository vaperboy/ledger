import SwiftUI
import GameCore
import Countries
import Businesses
import Simulation
import Events

extension View {
    func decisionPopup(_ store: GameStore) -> some View {
        modifier(DecisionPopupModifier(store: store))
    }
}

private struct DecisionPopupModifier: ViewModifier {
    let store: GameStore
    @State private var last: DecisionPopupItem?

    func body(content: Content) -> some View {
        let item: DecisionPopupItem? = store.shownDecision
        return content
            .onChange(of: item, initial: true) { _, new in if let new { last = new } }
            .modifier(MBPopupModifier(key: "decision", priority: .decision, active: item != nil, draw: DecisionPage.draw,
                                      onClose: { if let item { store.finishDecision(item) } }, onDismiss: nil,
                                      card: { () -> AnyView in
                                          guard let shown = item ?? last else { return AnyView(EmptyView()) }
                                          return AnyView(DecisionPopupCard(item: shown).id(shown).environment(store))
                                      }))
    }
}

enum DecisionPage {
    static let draw = MBPopupDraw.drawer(title: "", detent: .page, bleed: false, paper: false)
    static let pictureHeight: CGFloat = 132
}

struct OfferChoice: Equatable {
    static let no = "No thanks"
    static func warning(daysLeft: Int?) -> String {
        guard let days = daysLeft else { return "It waits in your Inbox until you answer" }
        return days <= 1 ? DayOffer.endWords(daysLeft: days) : "It waits in your Inbox for \(days) days"
    }

    var yes: String
    var figureLabel: String?
    var figure: Double?

    static func make(_ offer: DayOffer, currency: Currency) -> OfferChoice {
        switch offer.kind {
        case .bulkOrder: return OfferChoice(yes: "Take the order", figureLabel: "You earn", figure: offer.gain)
        case .cheapLease: return OfferChoice(yes: "Take the offer", figureLabel: "You save", figure: offer.saving)
        case .pressStory: return OfferChoice(yes: "Pay " + currency.amount(offer.fee), figureLabel: nil, figure: nil)
        }
    }
}

struct OfferRow: Equatable, Identifiable {
    var label: String
    var value: String
    var good: Bool = false
    var id: String { label }

    static func rows(_ offer: DayOffer, currency: Currency) -> [OfferRow] {
        switch offer.kind {
        case .cheapLease:
            return [OfferRow(label: "Rent for \(DayOffers.leaseWeeks) weeks", value: Figures.percent(DayOffers.leaseCut, decimals: 0) + " lower"),
                    OfferRow(label: "You pay now", value: currency.amount(offer.fee)),
                    OfferRow(label: "You save", value: currency.amount(offer.saving), good: true)]
        case .bulkOrder:
            return [OfferRow(label: "You earn", value: currency.amount(offer.gain), good: true)]
        case .pressStory:
            return [OfferRow(label: "You pay now", value: currency.amount(offer.fee))]
        }
    }

    static func headline(_ offer: DayOffer) -> String {
        offer.kind == .cheapLease ? "Cheaper rent for half a year" : offer.title
    }
}

private struct DecisionPicture: View {
    let companyID: Int

    @Environment(GameStore.self) private var store

    var body: some View {
        if let e = store.engine, let co = e.state.company(companyID) {
            let style = e.companyStyle(companyID: co.id)
            CompanyBackdrop(backdropID: e.companyBackdrop(companyID: co.id), tradeID: co.type, still: true)
                .frame(maxWidth: .infinity)
                .frame(height: DecisionPage.pictureHeight)
                .overlay {
                    LinearGradient(colors: [.clear, LookTone.scrimColour.color.opacity(0.75)], startPoint: .center, endPoint: .bottom)
                }
                .overlay(alignment: .bottomLeading) {
                    HStack(spacing: MB.Space.m) {
                        LogoTile(logoID: e.companyLogoID(companyID: co.id), tradeID: co.type, hue: style.theme, mark: style.badge, size: MB.Space.touch, still: true)
                        VStack(alignment: .leading, spacing: 0) {
                            Text(co.name).mbText(.name, color: .white).lineLimit(2)
                            Text(e.tradeName(co) + " in " + e.cityName(co)).mbText(.caption, color: .white).lineLimit(1)
                        }
                        .mbPictureText()
                    }
                    .padding(MB.Space.m)
                }
                .clipShape(RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous))
                .accessibilityElement(children: .combine)
        }
    }
}

struct DecisionAnswered: Equatable {
    var id: Int
    var companyID: Int
    var title: String
    var lines: [String]
    var good: Bool
    var cashChange: Double
    var cash: Double
}

struct DecisionPopupCard: View {
    let item: DecisionPopupItem

    @Environment(GameStore.self) private var store
    @State private var opened: Int?

    static func place(total: Int, left: Int) -> String {
        guard total > 1, left > 0, left <= total else { return "" }
        return "\(total - left + 1) of \(total)"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.l) {
            content
        }
        .frame(maxWidth: 480)
        .frame(maxWidth: .infinity)
    }

    private var place: String { Self.place(total: store.decisionTotal, left: store.decisionQueue.count) }

    private func top(_ title: String) -> some View {
        VStack(spacing: 0) {
            Text(title).mbText(.screenTitle).accessibilityAddTraits(.isHeader)
            if !place.isEmpty { Text(place).mbText(.caption, color: MB.inkSoft) }
        }
        .frame(maxWidth: .infinity)
    }

    private func footer(_ line: String) -> some View {
        HStack(alignment: .top, spacing: MB.Space.m) {
            VStack(spacing: MB.Space.xxs) {
                Button("Decide later") { store.postponeDecision(item) }
                    .buttonStyle(MBQuietButtonStyle(textOnly: true))
                    .frame(minHeight: MB.Space.touch)
                    .accessibilityIdentifier("popup-close")
                Text(line).mbText(.caption, color: MB.inkSoft).multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("day-event-gone")
            }
            .frame(maxWidth: .infinity)
            VStack(spacing: MB.Space.xxs) {
                Button("Open inbox \u{203A}") {
                    store.decisionQueue = []
                    store.openApp(.inbox, tab: .inbox)
                }
                .buttonStyle(MBQuietButtonStyle(textOnly: true))
                .frame(minHeight: MB.Space.touch)
                .accessibilityIdentifier("home-decisions-waiting")
                Text("All your questions").mbText(.caption, color: MB.inkSoft)
            }
            .frame(maxWidth: .infinity)
        }
    }

    @ViewBuilder private var content: some View {
        switch item {
        case .offer:
            if let e = store.engine, let offer = e.dayOffer {
                offerPage(offer, currency: e.offerCurrency(offer))
                    .mbSheetTitle(offer.title)
            }
        case .message(let id):
            if let done = store.decisionAnswered, done.id == id {
                resultPage(done)
            } else if let e = store.engine, let m = e.state.messages.first(where: { (x: Message) -> Bool in x.id == id }) {
                choicePage(DecisionCardSummary.make(m, in: e))
            }
        }
    }

    private func offerPage(_ offer: DayOffer, currency: Currency) -> some View {
        let choice: OfferChoice = OfferChoice.make(offer, currency: currency)
        let rows: [OfferRow] = OfferRow.rows(offer, currency: currency)
        return VStack(alignment: .leading, spacing: MB.Space.l) {
            top("An offer")
            DecisionPicture(companyID: offer.companyID)
            Text(OfferRow.headline(offer)).mbText(.momentTitle).fixedSize(horizontal: false, vertical: true)
            if offer.kind != .cheapLease {
                Text(offer.detail).mbText(.body, color: MB.ink).fixedSize(horizontal: false, vertical: true)
            }
            VStack(spacing: 0) {
                ForEach(rows) { (row: OfferRow) in
                    if row.id != rows.first?.id { MBHairline() }
                    HStack(spacing: MB.Space.s) {
                        Text(row.label).mbText(.body, color: MB.inkSoft)
                        Spacer(minLength: MB.Space.s)
                        Text(row.value).mbText(.cardFigure, color: row.good ? MB.gain : MB.ink).lineLimit(1).minimumScaleFactor(0.6)
                    }
                    .frame(minHeight: MB.Space.row + MB.Space.s)
                    .accessibilityElement(children: .combine)
                }
            }
            HStack(spacing: MB.Space.s) {
                Button { store.settleDayOffer(take: false) } label: { Text(OfferChoice.no).frame(maxWidth: .infinity) }
                    .buttonStyle(MBSecondaryButtonStyle(size: .large))
                    .accessibilityIdentifier("day-event-skip")
                Button { store.settleDayOffer(take: true) } label: { Text(choice.yes).frame(maxWidth: .infinity) }
                    .buttonStyle(MBPrimaryButtonStyle(size: .large))
                    .accessibilityIdentifier("day-event-take")
            }
            footer(OfferChoice.warning(daysLeft: store.engine?.dayOfferDaysLeft))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    static func waitWords(weeksLeft: Int?) -> String {
        guard let weeks = weeksLeft else { return "It waits in your Inbox" }
        return weeks <= 1 ? "It waits until next week" : "It waits for \(weeks) weeks"
    }

    static func opensLoans(_ message: Message, option: Int) -> Bool {
        CashWatch.code(of: message, option: option) == "borrow"
    }

    static func priceWords(cost: Double?, income: Double, currency: Currency) -> String {
        if let cost, cost > 0 { return currency.amount(cost) }
        return income > 0 ? currency.change(income) : ""
    }

    private func money(_ messageID: Int, option: Int) -> (cost: Double?, income: Double) {
        guard let m = store.engine?.state.messages.first(where: { (x: Message) -> Bool in x.id == messageID }), m.options.indices.contains(option) else { return (nil, 0) }
        return (DecisionConfirm.confirmation(for: m, option: option).amount, max(0, m.options[option]["fx"]["cash"].double))
    }

    private func sender(_ summary: DecisionCardSummary) -> some View {
        HStack(spacing: MB.Space.m) {
            SenderMark(face: summary.face, crest: summary.crest, name: summary.sender) {
                MBIconView(.question, size: MB.Icon.l, color: MB.brass)
            }
            .frame(width: MBPortrait.Size.m.rawValue, height: MBPortrait.Size.m.rawValue)
            VStack(alignment: .leading, spacing: 0) {
                Text(summary.sender).mbText(.name, color: MB.ink)
                if !summary.role.isEmpty { Text(summary.role).mbText(.caption, color: MB.inkSoft) }
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }

    private func choicePage(_ summary: DecisionCardSummary) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.l) {
            top("A question for you")
            if let band = summary.look.band {
                MBPictureBand(art: .painting(band), kind: "", height: DecisionPage.pictureHeight)
            } else {
                DecisionPicture(companyID: summary.companyID)
            }
            sender(summary)
            VStack(alignment: .leading, spacing: MB.Space.xs) {
                if let caption = summary.look.caption { Text(caption).mbText(.micro, color: MB.inkFaint) }
                Text(summary.question).mbText(.momentTitle).fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("home-decision-question")
                if !summary.facts.isEmpty {
                    Text(summary.facts).mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("home-decision-facts")
                }
            }
            ForEach(summary.options) { (o: DecisionOptionSummary) in optionCard(o, summary) }
            footer(Self.waitWords(weeksLeft: weeksLeft(summary.id)))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("decision-panel")
    }

    private func weeksLeft(_ id: Int) -> Int? {
        guard let e = store.engine, let m = e.state.messages.first(where: { (x: Message) -> Bool in x.id == id }), let until = m.expiresWeek else { return nil }
        return max(1, until - e.state.week)
    }

    @ViewBuilder private func optionCard(_ o: DecisionOptionSummary, _ summary: DecisionCardSummary) -> some View {
        let sums: (cost: Double?, income: Double) = money(summary.id, option: o.id)
        let currency: Currency? = store.engine?.homeCurrency
        let price: String = currency.map { (c: Currency) -> String in Self.priceWords(cost: sums.cost, income: sums.income, currency: c) } ?? ""
        let isOpen: Bool = opened == o.id
        let folded: Bool = opened != nil && !isOpen
        VStack(alignment: .leading, spacing: MB.Space.s) {
            HStack(spacing: MB.Space.m) {
                Text(o.title).mbText(.name, color: o.refusal == nil && !folded ? MB.ink : MB.inkFaint).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: MB.Space.s)
                Text(price).mbText(.rowFigure, color: folded ? MB.inkFaint : MB.ink).lineLimit(1).minimumScaleFactor(0.6)
            }
            if !folded {
                if let refusal = o.refusal {
                    Text(refusal).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("home-decision-refusal-\(o.id)")
                } else if !o.effect.isEmpty {
                    Text(o.effect).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                }
                if isOpen {
                    if let currency, let cash = store.engine?.state.cash {
                        sumRow("You have", currency.amount(cash))
                        if let cost = sums.cost { sumRow("Left after you pay", currency.amount(cash - cost)) }
                    }
                    HStack(spacing: MB.Space.s) {
                        Button("Back") { withAnimation(MBMotion.enter) { opened = nil } }
                            .buttonStyle(MBSecondaryButtonStyle(size: .large))
                            .fixedSize()
                            .accessibilityIdentifier("choice-back")
                        Button { commit(o, summary) } label: {
                            Text(sums.cost.flatMap { (c: Double) -> String? in currency.map { (cur: Currency) -> String in "Pay " + cur.amount(c) } } ?? "Yes, do it")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(MBPrimaryButtonStyle(size: .large))
                        .accessibilityIdentifier("home-decision-confirm")
                    }
                } else {
                    HStack {
                        Spacer(minLength: 0)
                        Button("Choose") { choose(o, summary) }
                            .buttonStyle(MBSecondaryButtonStyle(size: .compact))
                            .fixedSize()
                            .disabled(o.refusal != nil)
                            .accessibilityLabel("Choose " + o.title)
                            .accessibilityIdentifier("home-decision-option-\(o.id)")
                    }
                }
            }
        }
        .padding(MB.Space.l)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous).fill(MBInk(MB.well)))
    }

    private func sumRow(_ label: String, _ value: String) -> some View {
        HStack(spacing: MB.Space.s) {
            Text(label).mbText(.caption, color: MB.inkSoft)
            Spacer(minLength: MB.Space.s)
            Text(value).mbText(.rowFigure, color: MB.ink).lineLimit(1).minimumScaleFactor(0.6)
        }
        .accessibilityElement(children: .combine)
    }

    private func resultPage(_ done: DecisionAnswered) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.l) {
            top("A question for you")
            DecisionPicture(companyID: done.companyID)
            HStack(spacing: MB.Space.m) {
                MBIconView(.check, size: MB.Icon.l, color: done.good ? MB.gain : MB.caution)
                Text(done.title).mbText(.momentTitle).fixedSize(horizontal: false, vertical: true)
            }
            ForEach(done.lines, id: \.self) { (line: String) in
                Text(line).mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            }
            if let currency = store.engine?.homeCurrency {
                if abs(done.cashChange) >= 0.5 { sumRow(done.cashChange < 0 ? "You paid" : "You got", currency.change(done.cashChange)) }
                sumRow("You have now", currency.amount(done.cash))
            }
            Button {
                store.finishDecision(item)
            } label: {
                Text(store.decisionQueue.count > 1 ? "Next question" : "Continue").frame(maxWidth: .infinity)
            }
            .buttonStyle(MBPrimaryButtonStyle(size: .large))
            .accessibilityIdentifier("decision-next")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("decision-result")
    }

    private func choose(_ o: DecisionOptionSummary, _ summary: DecisionCardSummary) {
        MBHaptics.play(.press)
        guard o.holds else {
            commit(o, summary)
            return
        }
        withAnimation(MBMotion.enter) { opened = o.id }
    }

    private func commit(_ o: DecisionOptionSummary, _ summary: DecisionCardSummary) {
        let message: Message? = store.engine?.state.messages.first { (x: Message) -> Bool in x.id == summary.id }
        let borrows: Bool = message.map { (m: Message) -> Bool in Self.opensLoans(m, option: o.id) } ?? false
        guard let answer = DecisionAnswering.applyOnCard(store, messageID: summary.id, option: o.id), answer.applied else { return }
        if borrows {
            store.decisionQueue = []
            store.openBank(tab: .loans)
            return
        }
        store.decisionAnswered = DecisionAnswered(id: summary.id, companyID: summary.companyID, title: o.title, lines: answer.lines,
                                                  good: answer.good, cashChange: answer.cashChange, cash: store.engine?.state.cash ?? 0)
    }
}
