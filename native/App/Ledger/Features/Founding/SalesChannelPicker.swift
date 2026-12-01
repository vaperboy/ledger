import SwiftUI
import GameCore
import Simulation

enum SalesChannelWords {
    static func pitch(_ channel: SalesChannel) -> String {
        switch channel {
        case .consumers:
            return "Customers buy straight from you and sales happen by themselves every week.\nMore customers, but lower prices and thinner margins."
        case .business:
            return "Companies and players order in bulk at better prices.\nOrders are rarer. Each contract comes to your Inbox; late deliveries cost your name."
        }
    }
}

struct SalesChannelPicker: View {
    var tradeID: String
    @Binding var channel: SalesChannel

    var body: some View {
        let options: [SalesChannel] = SalesChannel.options(tradeID: tradeID)
        if options.count > 1 {
            CardSection("How you sell") {
                Text("Choose once, now. It cannot be changed after the company starts.")
                    .textStyle(.caption, tint: Theme.inkFaint).fixedSize(horizontal: false, vertical: true)
                ForEach(options, id: \.self) { (o: SalesChannel) in
                    ChoiceCard(title: o.title, subtitle: SalesChannelWords.pitch(o), selected: channel == o) { channel = o }
                        .accessibilityIdentifier("sell-channel-\(o.rawValue)")
                }
            }
        }
    }
}
