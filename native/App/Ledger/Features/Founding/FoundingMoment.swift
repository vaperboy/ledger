import SwiftUI
import Countries

/// The founding layout of the moment stage: the company's name and what the founding cost.
struct FoundingMoment: View {
    struct Summary: Equatable {
        var companyName: String
        var tradeID: String
        var tradeName: String
        var cityName: String
        var cost: Double
        var cashBefore: Double
        var cashAfter: Double
        var loan: Double
        var currency: Currency
        var dateText: String
        var first: Bool
        var companyID: Int?
        var opensLine: String
    }

    @Environment(GameStore.self) private var store

    var body: some View {
        if let m = FoundingCenter.shared.moment {
            VStack(spacing: 16) {
                Text(m.companyName).font(.title.weight(.semibold)).foregroundStyle(MB.ink)
                Text("\(m.companyName) opens in \(m.cityName). \(m.currency.display(m.cashAfter)) stays in your account.")
                    .font(.body).foregroundStyle(MB.inkSoft).multilineTextAlignment(.center)
                Button("Continue") { FoundingCenter.shared.leave(store: store) }
                    .buttonStyle(.bordered)
                    .accessibilityIdentifier("founding-continue")
            }
            .padding(30)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(MB.groundDeep.ignoresSafeArea())
            .task { FoundingCenter.shared.choreographyDone() }
        }
    }
}
