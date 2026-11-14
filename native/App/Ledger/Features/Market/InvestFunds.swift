import SwiftUI
import GameCore
import Countries
import Businesses
import Finance
import Events
import Simulation

/// Offers to invest that wait for an answer: a stake in a big company and the private equity funds open this year.
/// What is already held shows with the positions above.
struct InvestOffersSection: View {
    @EnvironmentObject var store: GameStore
    @Environment(\.outsidePalette) private var P
    var engine: GameEngine
    @State private var fundOffer: String?

    var body: some View {
        let cur: Currency = engine.homeCurrency
        let offers: [PrivateEquity.Offer] = engine.privateEquityOffersOnTable
        VStack(alignment: .leading, spacing: Theme.Space.s) {
            if let o = engine.bigMeetingOffer {
                MarketLabel(title: "Stake on offer")
                BigMeetingOfferBlock(engine: engine, offer: o)
            }
            MarketLabel(title: "Funds open this year", note: offers.isEmpty ? "" : "\(offers.count)")
            if offers.isEmpty {
                Text("A new set of private equity funds opens every calendar year.").textStyle(.caption, tint: P.inkFaint)
            }
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(offers.enumerated()), id: \.element.id) { item in
                    if item.offset > 0 { Hairline() }
                    offerRow(item.element, cur)
                }
            }
        }
        .centerSheet(item: Binding(get: { fundOffer.map { (id: String) -> FundSheetID in FundSheetID(id: id) } }, set: { fundOffer = $0?.id }),
                     title: "", category: .medium, tone: .investment) { (s: FundSheetID) in FundCommitSheet(offerID: s.id).environmentObject(store) }
    }

    private func offerRow(_ o: PrivateEquity.Offer, _ cur: Currency) -> some View {
        LedgerRow(title: o.name,
                  subtitle: "\(PrivateEquity.styles[o.style]?.name ?? o.style) \u{00B7} \(o.trackRecord)",
                  value: cur.tidyShort(o.minimum), valueNote: "smallest commitment",
                  pill: "Commit", pillTone: .good,
                  identifier: "invest-fund-offer-\(o.id)") { fundOffer = o.id }
    }
}

struct FundSheetID: Identifiable, Equatable {
    var id: String
}
