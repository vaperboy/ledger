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

struct DecisionPicture: View {
    let companyID: Int
    var sender: DecisionCardSummary? = nil
    var whose = false

    @Environment(GameStore.self) private var store

    var body: some View {
        if let e = store.engine, let co = e.state.company(companyID) {
            let style = e.companyStyle(companyID: co.id)
            let logo = LogoTile(logoID: e.companyLogoID(companyID: co.id), tradeID: co.type, hue: style.theme, mark: style.badge, size: MB.Space.touch, still: true)
            CompanyBackdrop(backdropID: e.companyBackdrop(companyID: co.id), tradeID: co.type, still: true)
                .frame(maxWidth: .infinity)
                .frame(height: DecisionPage.pictureHeight)
                .overlay {
                    LinearGradient(colors: [.clear, LookTone.scrimColour.color.opacity(0.75)], startPoint: .center, endPoint: .bottom)
                }
                .overlay(alignment: .bottomLeading) {
                    HStack(spacing: MB.Space.m) {
                        if let sender, let face = sender.face, sender.sender != co.name {
                            SenderMark(face: face, crest: nil, name: sender.sender) { EmptyView() }
                                .frame(width: MB.Space.touch, height: MB.Space.touch)
                                .overlay(alignment: .bottomTrailing) { logo.scaleEffect(0.45, anchor: .bottomTrailing) }
                            words(sender.sender, Self.role(sender, company: co.name, managed: co.managerID.flatMap { e.state.people[$0]?.name }))
                        } else {
                            logo
                            words(co.name, (whose ? "Your " : "") + place(e, co))
                        }
                    }
                    .padding(MB.Space.m)
                }
                .clipShape(RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous))
                .accessibilityElement(children: .combine)
        }
    }

    static func role(_ sender: DecisionCardSummary, company: String, managed: String?) -> String {
        sender.sender == managed ? "Manager, " + company : company
    }

    private func place(_ e: GameEngine, _ co: Company) -> String {
        let trade: String = e.tradeName(co)
        return (whose ? trade.lowercased() : trade) + " in " + e.cityName(co)
    }

    private func words(_ name: String, _ line: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(name).mbText(.name, color: .white).lineLimit(2)
            Text(line).mbText(.caption, color: .white).lineLimit(2)
        }
        .mbPictureText()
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
    var option = 0
}

struct DecisionPopupCard: View {
    let item: DecisionPopupItem

    @Environment(GameStore.self) private var store
    @State private var helping = false

    static let dayHelp = "Pick one. It plays out on the next open day. If you pick none, the day runs as usual."

    static func place(total: Int, left: Int) -> String {
        guard total > 1, left > 0, left <= total else { return "" }
        return "\(total - left + 1) of \(total)"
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

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.l) {
            content
        }
        .frame(maxWidth: 480)
        .frame(maxWidth: .infinity)
    }

    private var place: String { Self.place(total: store.decisionTotal, left: store.decisionQueue.count) }

    private func top(_ title: String, day: Bool = false) -> some View {
        VStack(spacing: MB.Space.s) {
            HStack(spacing: MB.Space.s) {
                if day {
                    MBRoundButton(icon: .back, label: "Back") { store.postponeDecision(item) }
                        .accessibilityIdentifier("decision-back")
                }
                VStack(spacing: 0) {
                    Text(title).mbText(.screenTitle).accessibilityAddTraits(.isHeader)
                    if !place.isEmpty { Text(place).mbText(.caption, color: MB.inkSoft) }
                }
                .frame(maxWidth: .infinity)
                if day {
                    MBRoundButton(icon: .question, label: "Help with this choice", lit: helping) { helping.toggle() }
                        .accessibilityIdentifier("decision-help")
                }
            }
            if day && helping {
                Text(Self.dayHelp).mbText(.caption, color: MB.inkSoft).multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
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
                top("A question for you")
                DecisionResultView(done: done, current: item, button: store.decisionQueue.count > 1 ? "Next question" : "Continue") {
                    store.finishDecision(item)
                }
            } else if let e = store.engine, let m = e.state.messages.first(where: { (x: Message) -> Bool in x.id == id }) {
                choicePage(DecisionCardSummary.make(m, in: e), day: m.actionID == DayMoves.action)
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
                    DecisionSumRow(label: row.label, value: row.value, color: row.good ? MB.gain : MB.ink)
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

    private func choicePage(_ summary: DecisionCardSummary, day: Bool) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.l) {
            top(day ? "Today's choice" : "A question for you", day: day)
            if let band = summary.look.band {
                MBPictureBand(art: .painting(band), kind: "", height: DecisionPage.pictureHeight)
            } else {
                DecisionPicture(companyID: summary.companyID, sender: summary)
            }
            VStack(alignment: .leading, spacing: MB.Space.xs) {
                if summary.companyID == 0 && !summary.sender.isEmpty { Text(summary.sender).mbText(.name, color: MB.ink) }
                if let caption = summary.look.caption { Text(caption).mbText(.micro, color: MB.inkFaint) }
                Text(summary.question).mbText(.momentTitle).fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("home-decision-question")
                if !summary.facts.isEmpty {
                    Text(summary.facts).mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("home-decision-facts")
                }
            }
            DecisionChoices(summary: summary, onAnswered: { (done: DecisionAnswered) in store.decisionAnswered = done })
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
}

struct DecisionSumRow: View {
    let label: String
    let value: String
    var color: Color = MB.ink

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: MB.Space.s) {
            Text(label).mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: MB.Space.s)
            Text(value).mbText(.cardFigure, color: color).lineLimit(1).minimumScaleFactor(0.6)
        }
        .frame(minHeight: MB.Space.row)
        .accessibilityElement(children: .combine)
    }
}

struct DecisionChoices: View {
    let summary: DecisionCardSummary
    var pay: PayRequest? = nil
    let onAnswered: (DecisionAnswered) -> Void
    var onLeave: () -> Void = {}

    @Environment(GameStore.self) private var store
    @Environment(\.dynamicTypeSize) private var type
    @State private var opened: Int?

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            if let pay {
                payChoices(pay)
            } else {
                ForEach(summary.options) { (o: DecisionOptionSummary) in optionCard(o) }
            }
        }
    }

    @ViewBuilder private func payChoices(_ pay: PayRequest) -> some View {
        if let e = store.engine {
            payLayout(pay, currency: e.state.company(pay.companyID).map { e.currency(for: $0) } ?? e.homeCurrency)
        }
    }

    @ViewBuilder private func payLayout(_ pay: PayRequest, currency: Currency) -> some View {
        if pay.choices.count == 2 && !type.isAccessibilitySize {
            HStack(alignment: .top, spacing: MB.Space.s) {
                ForEach(pay.choices) { (c: PayRequest.Choice) in
                    payButton(c) {
                        VStack(spacing: MB.Space.xxs) {
                            Text(PayAskWords.title(c.kind)).mbText(.name)
                            Text(PayAskWords.full(c.kind, pay: pay, currency: currency)).mbText(.caption, color: MB.inkSoft)
                        }
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                }
            }
            .fixedSize(horizontal: false, vertical: true)
        } else {
            ForEach(pay.choices) { (c: PayRequest.Choice) in
                payButton(c) {
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: MB.Space.s) {
                            Text(PayAskWords.title(c.kind)).mbText(.name).lineLimit(1)
                            Spacer(minLength: MB.Space.s)
                            Text(PayAskWords.brief(c.kind, pay: pay, currency: currency)).mbText(.caption, color: MB.inkSoft).lineLimit(1)
                        }
                        VStack(alignment: .leading, spacing: MB.Space.xxs) {
                            Text(PayAskWords.title(c.kind)).mbText(.name)
                            Text(PayAskWords.brief(c.kind, pay: pay, currency: currency)).mbText(.caption, color: MB.inkSoft)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
        }
    }

    private func payButton<Words: View>(_ choice: PayRequest.Choice, @ViewBuilder words: () -> Words) -> some View {
        let option: DecisionOptionSummary? = summary.options.first { $0.id == choice.option }
        return Button {
            if let option { choose(option) }
        } label: {
            words()
                .fixedSize(horizontal: false, vertical: true)
                .padding(MB.Space.m)
                .frame(maxWidth: .infinity, minHeight: MB.Space.touch)
                .background(RoundedRectangle(cornerRadius: MB.Radius.control, style: .continuous).fill(MBInk(MB.well)))
                .contentShape(Rectangle())
        }
        .buttonStyle(MBRowButtonStyle())
        .accessibilityIdentifier("home-decision-option-\(choice.option)")
    }

    private func money(_ option: Int) -> (cost: Double?, income: Double) {
        guard let m = store.engine?.state.messages.first(where: { (x: Message) -> Bool in x.id == summary.id }), m.options.indices.contains(option) else { return (nil, 0) }
        return (DecisionConfirm.confirmation(for: m, option: option).amount, max(0, m.options[option]["fx"]["cash"].double))
    }

    @ViewBuilder private func optionCard(_ o: DecisionOptionSummary) -> some View {
        let sums: (cost: Double?, income: Double) = money(o.id)
        let currency: Currency? = store.engine?.homeCurrency
        let price: String = currency.map { (c: Currency) -> String in DecisionPopupCard.priceWords(cost: sums.cost, income: sums.income, currency: c) } ?? ""
        let isOpen: Bool = opened == o.id
        let folded: Bool = opened != nil && !isOpen
        VStack(alignment: .leading, spacing: MB.Space.s) {
            if isOpen {
                optionHeading(o, price: price, folded: folded)
                effect(o)
                if let currency, let cash = store.engine?.state.cash {
                    DecisionSumRow(label: "You have", value: currency.amount(cash))
                    if let cost = sums.cost { DecisionSumRow(label: "Left after you pay", value: currency.amount(cash - cost)) }
                }
                HStack(spacing: MB.Space.s) {
                    Button("Back") { withAnimation(MBMotion.enter) { opened = nil } }
                        .buttonStyle(MBSecondaryButtonStyle(size: .large))
                        .fixedSize()
                        .accessibilityIdentifier("choice-back")
                    Button { commit(o) } label: {
                        Text(sums.cost.flatMap { (c: Double) -> String? in currency.map { (cur: Currency) -> String in "Pay " + cur.amount(c) } } ?? "Yes, do it")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(MBPrimaryButtonStyle(size: .large))
                    .accessibilityIdentifier("home-decision-confirm")
                }
            } else if folded {
                optionHeading(o, price: price, folded: folded)
            } else {
                let layout: AnyLayout = type.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: MB.Space.s)) : AnyLayout(HStackLayout(alignment: .center, spacing: MB.Space.m))
                layout {
                    VStack(alignment: .leading, spacing: MB.Space.xs) {
                        optionHeading(o, price: price, folded: folded)
                        effect(o)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    Button("Choose") { choose(o) }
                        .buttonStyle(MBSecondaryButtonStyle(size: .compact))
                        .fixedSize()
                        .disabled(o.refusal != nil)
                        .accessibilityLabel("Choose " + o.title)
                        .accessibilityIdentifier("home-decision-option-\(o.id)")
                }
            }
        }
        .padding(MB.Space.l)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous).fill(MBInk(MB.well)))
    }

    private func optionHeading(_ o: DecisionOptionSummary, price: String, folded: Bool) -> some View {
        HStack(spacing: MB.Space.m) {
            Text(o.title).mbText(.name, color: o.refusal == nil && !folded ? MB.ink : MB.inkFaint).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: MB.Space.s)
            Text(price).mbText(.rowFigure, color: folded ? MB.inkFaint : MB.ink).lineLimit(1).minimumScaleFactor(0.6)
        }
    }

    @ViewBuilder private func effect(_ o: DecisionOptionSummary) -> some View {
        if let refusal = o.refusal {
            Text(refusal).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("home-decision-refusal-\(o.id)")
        } else {
            Text(o.effect).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
        }
    }

    private func choose(_ o: DecisionOptionSummary) {
        MBHaptics.play(.press)
        guard o.holds else {
            commit(o)
            return
        }
        withAnimation(MBMotion.enter) { opened = o.id }
    }

    private func commit(_ o: DecisionOptionSummary) {
        let message: Message? = store.engine?.state.messages.first { (x: Message) -> Bool in x.id == summary.id }
        let borrows: Bool = message.map { (m: Message) -> Bool in DecisionPopupCard.opensLoans(m, option: o.id) } ?? false
        if store.openLateContract(messageID: summary.id, option: o.id) {
            onLeave()
            return
        }
        guard let answer = DecisionAnswering.applyOnCard(store, messageID: summary.id, option: o.id), answer.applied else { return }
        if borrows {
            store.decisionQueue = []
            onLeave()
            store.openBank(tab: .loans)
            return
        }
        onAnswered(DecisionAnswered(id: summary.id, companyID: summary.companyID, title: o.title, lines: answer.lines,
                                    good: answer.good, cashChange: answer.cashChange, cash: store.engine?.state.cash ?? 0, option: o.id))
    }
}

enum PayAskWords {
    static func title(_ kind: PayRequest.Choice.Kind) -> String {
        switch kind {
        case .give: return "Give the raise"
        case .wait(let weeks): return "Wait \(weeks) weeks"
        case .refuse: return "Say no"
        }
    }

    static func brief(_ kind: PayRequest.Choice.Kind, pay: PayRequest, currency: Currency) -> String {
        switch kind {
        case .give: return currency.amount(pay.more) + " more a month"
        case .wait: return "then you must answer"
        case .refuse: return pay.firstName + " may leave"
        }
    }

    static func full(_ kind: PayRequest.Choice.Kind, pay: PayRequest, currency: Currency) -> String {
        switch kind {
        case .give: return "costs " + currency.amount(pay.more) + " more a month"
        case .wait: return "then you must answer"
        case .refuse: return "costs nothing, but " + pay.firstName + " may leave"
        }
    }
}
