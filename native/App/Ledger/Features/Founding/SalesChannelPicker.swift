import SwiftUI
import GameCore
import Simulation
import Businesses

enum SalesChannelWords {
    static func pitch(_ channel: SalesChannel, tradeID: String) -> String {
        switch channel {
        case .consumers:
            return "Customers buy straight from you and sales happen by themselves every week.\nMore customers, but lower prices and thinner margins."
        case .business:
            if SalesChannel.serviceSuppliers.contains(tradeID) {
                return "Companies book you on contracts at better prices.\nJobs are rarer. Each contract comes to your Inbox; missed dates cost your name."
            }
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
            MBCardSection("How you sell") {
                Text("Choose once, now. It cannot be changed after the company starts.")
                    .mbText(.caption, color: MB.inkFaint).fixedSize(horizontal: false, vertical: true)
                ForEach(options, id: \.self) { (o: SalesChannel) in
                    MBChoiceRow(title: o.title, subtitle: SalesChannelWords.pitch(o, tradeID: tradeID), selected: channel == o) { channel = o }
                        .accessibilityIdentifier("sell-channel-\(o.rawValue)")
                }
            }
        }
    }
}
