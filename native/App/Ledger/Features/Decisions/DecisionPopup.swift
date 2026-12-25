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
        daysLeft.map { (days: Int) -> String in DayOffer.endWords(daysLeft: days) } ?? "Open until you answer"
    }

    var yes: String
    var figureLabel: String?
    var figure: Double?

    static func make(_ offer: DayOffer, currency: Currency) -> OfferChoice {
        switch offer.kind {
        case .bulkOrder: return OfferChoice(yes: "Take the order", figureLabel: "You earn", figure: offer.gain)
        case .cheapLease: return OfferChoice(yes: "Pay " + currency.amount(offer.fee), figureLabel: "You save", figure: offer.saving)
        case .pressStory: return OfferChoice(yes: "Pay " + currency.amount(offer.fee), figureLabel: nil, figure: nil)
        }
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
                .clipShape(RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous))
                .overlay(alignment: .bottomLeading) {
                    LogoTile(logoID: e.companyLogoID(companyID: co.id), tradeID: co.type, hue: style.theme, mark: style.badge, size: MB.Space.touch, still: true)
                        .padding(MB.Space.m)
                }
                .accessibilityHidden(true)
        }
    }
}

struct DecisionPopupCard: View {
    let item: DecisionPopupItem

    @Environment(GameStore.self) private var store

    var body: some View {
        VStack(spacing: MB.Space.l) {
            content
        }
        .frame(maxWidth: 480)
        .frame(maxWidth: .infinity)
    }

    private var laterButton: some View {
        Button("Decide later") { store.postponeDecision(item) }
            .buttonStyle(MBQuietButtonStyle(textOnly: true))
            .frame(minHeight: MB.Space.touch)
            .accessibilityIdentifier("popup-close")
    }

    @ViewBuilder private var content: some View {
        switch item {
        case .offer:
            if let e = store.engine, let offer = e.dayOffer {
                offerPage(offer, currency: e.offerCurrency(offer))
                    .mbSheetTitle(offer.title)
                laterButton
            }
        case .message(let id):
            if let e = store.engine, let m = e.state.messages.first(where: { (x: Message) -> Bool in x.id == id }) {
                let summary: DecisionCardSummary = DecisionCardSummary.make(m, in: e)
                if summary.look.band == nil { DecisionPicture(companyID: summary.companyID) }
                DecisionPanel(summary: summary, currencyCode: e.homeCurrency.country.currencyCode, animatesIn: false, flat: true,
                              onResolved: { store.postponeDecision(item) })
                laterButton
            }
        }
    }

    private func offerPage(_ offer: DayOffer, currency: Currency) -> some View {
        let choice: OfferChoice = OfferChoice.make(offer, currency: currency)
        return VStack(alignment: .leading, spacing: MB.Space.l) {
            DecisionPicture(companyID: offer.companyID)
            if let label = choice.figureLabel, let figure = choice.figure {
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(label).mbText(.caption, color: MB.inkSoft)
                    MBMoney(amount: figure, currency: currency, role: .heroFigure)
                }
            }
            Text(offer.detail).mbText(.body, color: MB.ink).fixedSize(horizontal: false, vertical: true)
            VStack(spacing: MB.Space.s) {
                Button { store.settleDayOffer(take: true) } label: { Text(choice.yes).frame(maxWidth: .infinity) }
                    .buttonStyle(MBPrimaryButtonStyle(size: .large))
                    .accessibilityIdentifier("day-event-take")
                Button { store.settleDayOffer(take: false) } label: { Text(OfferChoice.no).frame(maxWidth: .infinity) }
                    .buttonStyle(MBSecondaryButtonStyle(size: .regular))
                    .accessibilityIdentifier("day-event-skip")
                Text(OfferChoice.warning(daysLeft: store.engine?.dayOfferDaysLeft)).mbText(.caption, color: MB.inkSoft)
                    .frame(maxWidth: .infinity)
                    .accessibilityIdentifier("day-event-gone")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
