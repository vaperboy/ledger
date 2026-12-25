import SwiftUI
import Simulation

struct DoubleGrantLink: View {
    @Environment(GameStore.self) private var store
    @Environment(AdCoordinator.self) private var ads
    @State private var paid: Double?

    var body: some View {
        if let extra = ads.doubleOffer(store), let currency = store.engine?.homeCurrency {
            HStack(spacing: MB.Space.s) {
                Button(ads.doubleIsFree ? "Double this week's grant, once a week" : "Watch an ad: double this week's grant") {
                    Task {
                        let amount: Double = await ads.watchForDouble(store)
                        if amount > 0 { paid = amount } else { store.tell("", "The ad did not finish. Nothing was paid.", tone: "n") }
                    }
                }
                .buttonStyle(MBQuietButtonStyle())
                .disabled(ads.isShowing)
                .accessibilityIdentifier("report-double-grant")
                MBMoney(amount: extra, currency: currency, role: .smallFigure, kind: .change)
            }
        } else if let paid, let currency = store.engine?.homeCurrency {
            HStack(spacing: MB.Space.s) {
                MBMoney(amount: paid, currency: currency, role: .rowFigure, kind: .change)
                Text("paid into your account").mbText(.caption, color: MB.inkSoft)
            }
        }
    }
}
