import SwiftUI
import GameCore
import Countries

struct InvestOffersSection: View {
    @Environment(GameStore.self) var store
    var summary: InvestSummary
    @Binding var ticket: MarketOrderKind?

    var body: some View {
        let cur: Currency? = store.engine?.homeCurrency
        VStack(alignment: .leading, spacing: MB.Space.m) {
            if let o = summary.bigMeetingOffer {
                Text("Stake on offer").mbText(.cardTitle, color: MB.ink)
                BigMeetingOfferBlock(offer: o)
            }
            VStack(alignment: .leading, spacing: MB.Space.s) {
                HStack {
                    Text("Funds open this year").mbText(.cardTitle, color: MB.ink)
                    Spacer(minLength: MB.Space.s)
                    if !summary.offers.isEmpty { Text("\(summary.offers.count)").mbText(.caption, color: MB.inkSoft) }
                }
                if summary.offers.isEmpty {
                    MBEmptyState(drawing: .calendar, title: "A new set of private equity funds opens every calendar year.")
                } else if let cur {
                    ForEach(summary.offers) { (o: FundOfferLine) in
                        MBRow(title: o.name, subtitle: o.subtitle, trailing: {
                            HStack(spacing: MB.Space.m) {
                                MBMoney(amount: o.minimum, currency: cur, role: .rowFigure, kind: .amount)
                                Button("Commit") { ticket = .fundCommit(offerID: o.id) }
                                    .buttonStyle(MBSecondaryButtonStyle(size: .small))
                                    .accessibilityIdentifier("invest-fund-offer-\(o.id)")
                            }
                            .fixedSize()
                        })
                    }
                }
            }
            .mbCard()
        }
    }
}
