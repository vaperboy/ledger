import Countries
import SwiftUI
import Simulation

struct HomeOfferCard: View {
    @Environment(GameStore.self) private var store
    @AppStorage("ledger.homeOfferHiddenOn") private var hiddenOn = 0
    private let session = StoreSession.shared
    @Environment(\.dynamicTypeSize) private var type

    private var today: Int { SeasonCatalog.today() }

    private var deal: StoreDeal? { session.deals.max { $0.percent < $1.percent } }

    var body: some View {
        if store.levelOpen(.store), hiddenOn != today, let deal {
            HStack(spacing: MB.Space.m) {
                Button {
                    MBHaptics.play(.tick)
                    StoreFocus.shared.target = "store-shelf"
                    store.openStore()
                } label: {
                    HStack(spacing: MB.Space.m) {
                        StoreScene(item: deal.item)
                            .frame(width: 44, height: 44)
                            .clipShape(RoundedRectangle(cornerRadius: MB.Radius.thumb, style: .continuous))
                        VStack(alignment: .leading, spacing: MB.Space.xxs) {
                            Text(deal.item.item.title).mbText(.name).lineLimit(type.isAccessibilitySize ? 3 : 1).minimumScaleFactor(0.8)
                            Text("\(Figures.percentPoints(Double(deal.percent), decimals: 0)) off, \(deal.price.formatted()) gold").mbText(.caption, color: MB.brass).lineLimit(2)
                        }
                        Spacer(minLength: MB.Space.s)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(MBPressStyle())
                .accessibilityIdentifier("home-offer-open")
                MBRoundButton(icon: .close, label: "Hide today's deal", size: 32) { hiddenOn = today }
                    .accessibilityIdentifier("home-offer-hide")
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .mbCard()
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("home-offer-card")
        }
    }
}
