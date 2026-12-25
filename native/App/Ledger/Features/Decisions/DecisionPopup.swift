import SwiftUI
import GameCore
import Countries
import Simulation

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
                                      onClose: { if let item { store.postponeDecision(item) } }, onDismiss: nil,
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

struct DecisionPopupCard: View {
    let item: DecisionPopupItem

    @Environment(GameStore.self) private var store
    @State private var pending: PendingAction?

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
        .mbConfirm($pending)
    }

    private func top(_ title: String) -> some View {
        ZStack {
            VStack(spacing: 0) {
                Text(title).mbText(.screenTitle).accessibilityAddTraits(.isHeader)
                let place: String = Self.place(total: store.decisionTotal, left: store.decisionQueue.count)
                if !place.isEmpty { Text(place).mbText(.caption, color: MB.inkSoft) }
            }
            .frame(maxWidth: .infinity)
            .padding(.horizontal, MB.Space.touch)
            HStack {
                Button {
                    MBHaptics.play(.tick)
                    store.postponeDecision(item)
                } label: {
                    MBIconView(.back, size: MB.Icon.m, color: MB.ink)
                        .frame(width: MB.Space.touch, height: MB.Space.touch)
                        .contentShape(Rectangle())
                }
                .buttonStyle(MBScalePressStyle(scale: 0.94))
                .accessibilityLabel("Back")
                .accessibilityIdentifier("choice-back")
                Spacer()
                MBInfoButton(title: title, text: "Pick one, or decide later. What you leave waits for you in your Inbox.",
                             label: "About this", identifier: "choice-help")
            }
        }
    }

    private func later(_ line: String) -> some View {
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
    }

    @ViewBuilder private var content: some View {
        switch item {
        case .offer:
            if let e = store.engine, let offer = e.dayOffer {
                offerPage(offer, currency: e.offerCurrency(offer))
                    .mbSheetTitle(offer.title)
            }
        case .message(let id):
            if let e = store.engine, let m = e.state.messages.first(where: { (x: Message) -> Bool in x.id == id }) {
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
            later(OfferChoice.warning(daysLeft: store.engine?.dayOfferDaysLeft))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func choicePage(_ summary: DecisionCardSummary) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.l) {
            top("Today\u{2019}s choice")
            if let band = summary.look.band {
                MBPictureBand(art: .painting(band), kind: "", height: DecisionPage.pictureHeight)
            } else {
                DecisionPicture(companyID: summary.companyID)
            }
            VStack(alignment: .leading, spacing: MB.Space.xs) {
                Text(summary.question).mbText(.momentTitle).fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("home-decision-question")
                if !summary.facts.isEmpty {
                    Text(summary.facts).mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("home-decision-facts")
                }
            }
            ForEach(summary.options) { (o: DecisionOptionSummary) in optionCard(o, summary) }
            later("It waits in your Inbox until Next day")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("decision-panel")
    }

    private func optionCard(_ o: DecisionOptionSummary, _ summary: DecisionCardSummary) -> some View {
        HStack(alignment: .center, spacing: MB.Space.m) {
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                Text(o.title).mbText(.name, color: o.refusal == nil ? MB.ink : MB.inkFaint).fixedSize(horizontal: false, vertical: true)
                if let refusal = o.refusal {
                    Text(refusal).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("home-decision-refusal-\(o.id)")
                } else if !o.effect.isEmpty {
                    Text(o.effect).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: MB.Space.s)
            Button("Choose") { choose(o, summary) }
                .buttonStyle(MBSecondaryButtonStyle(size: .compact))
                .fixedSize()
                .disabled(o.refusal != nil)
                .accessibilityLabel("Choose " + o.title)
                .accessibilityIdentifier("home-decision-option-\(o.id)")
        }
        .padding(MB.Space.l)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous).fill(MBInk(MB.well)))
    }

    private func choose(_ o: DecisionOptionSummary, _ summary: DecisionCardSummary) {
        MBHaptics.play(.press)
        guard o.holds else {
            commit(o, summary)
            return
        }
        pending = PendingAction(title: o.title, message: o.effect.isEmpty ? summary.question : o.effect, button: o.title,
                                tone: .info) { commit(o, summary) }
    }

    private func commit(_ o: DecisionOptionSummary, _ summary: DecisionCardSummary) {
        guard let answer = DecisionAnswering.applyOnCard(store, messageID: summary.id, option: o.id), answer.applied else { return }
        store.postponeDecision(item)
    }
}
