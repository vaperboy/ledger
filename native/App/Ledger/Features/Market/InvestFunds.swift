import SwiftUI
import GameCore
import Countries

struct InvestOffersSection: View {
    @Environment(GameStore.self) var store
    var summary: InvestSummary
    var open: (MarketRoute) -> Void

    var body: some View {
        let cur: Currency? = store.engine?.homeCurrency
        VStack(alignment: .leading, spacing: MB.Space.m) {
            if let o = summary.bigMeetingOffer {
                Text("Stake on offer").mbText(.cardTitle, color: MB.ink)
                BigMeetingOfferBlock(offer: o)
            }
            InvestSection(title: summary.offers.isEmpty ? "No funds open right now" : "Funds open this year", trailing: {
                if !summary.offers.isEmpty { Text("\(summary.offers.count)").mbText(.caption, color: MB.inkSoft) }
            }) {
                if summary.offers.isEmpty {
                    Text("No funds are open right now. A new set of private equity funds opens every calendar year.")
                        .mbText(.caption, color: MB.inkSoft)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                } else if let cur {
                    MBRowStack {
                        ForEach(summary.offers) { (o: FundOfferLine) in
                            MBRow(title: o.name, subtitle: o.subtitle, leading: { MBIconWell(icon: .group) }, trailing: {
                                HStack(spacing: MB.Space.m) {
                                    MBMoney(amount: o.minimum, currency: cur, role: .rowFigure, kind: .amount)
                                    Button("Invest") { open(.order(.fundCommit(offerID: o.id))) }
                                        .buttonStyle(MBSecondaryButtonStyle(size: .small))
                                        .accessibilityIdentifier("invest-fund-offer-\(o.id)")
                                }
                                .mbFixedUnlessLarge()
                            })
                        }
                    }
                }
            }
        }
    }
}
