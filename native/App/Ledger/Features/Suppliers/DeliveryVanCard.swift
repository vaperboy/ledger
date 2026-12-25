import SwiftUI
import GameCore
import Countries
import Businesses
import Simulation

struct DeliveryVanCard: View {
    @Environment(GameStore.self) var store
    var tripID: String
    var countryCode: String
    var cityID: String
    var onClose: () -> Void
    var onOpenCompany: ((Int) -> Void)?

    var body: some View {
        if let e = store.engine, let read = e.deliveryCard(tripID: tripID, countryCode: countryCode, cityID: cityID) {
            let cur: Currency = DeliveryMoney.home(e)
            VStack(alignment: .leading, spacing: MB.Space.s) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: MB.Space.xxs) {
                        Text("\(read.goodName), \(read.units) \(read.unitName)").mbText(.cardTitle)
                        Text(route(read)).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: MB.Space.s)
                    closer
                }
                MBRow(title: "Arrives", leading: { MBIconView(.truck, size: 16, color: MB.gain) }, trailing: { Text("today \(clock(read.arrivesMinute))").mbText(.rowFigure) })
                if read.tripCost > 0 {
                    MBRow(title: "This trip costs", leading: { MBIconView(.tag, size: 16, color: MB.gain) }, trailing: { Text(DeliveryMoney.text(read.tripCost, cur)).mbText(.rowFigure) })
                    NavigationLink { DeliverySpeedScreen(companyID: read.companyID, good: read.good.rawValue, sellerID: read.sellerID) } label: {
                        MBRow(title: "Speed: \(DeliveryWords.speed(read.speed).lowercased())", leading: { MBIconView(.chartUp, size: 16, color: MB.gain) }, trailing: { Text("Change").mbText(.rowFigure) })
                    }
                    .buttonStyle(MBPressStyle())
                }
                if let sender = read.senderCompanyID, let onOpenCompany {
                    Button("Open \(read.fromName)") { onOpenCompany(sender) }
                        .buttonStyle(MBSecondaryButtonStyle(size: .large))
                        .accessibilityIdentifier("van-open-company")
                }
            }
            .mbCard()
            .accessibilityIdentifier("van-card")
        } else {
            HStack {
                Text("This delivery is no longer on the road.").mbText(.body, color: MB.inkSoft)
                Spacer(minLength: MB.Space.s)
                closer
            }
            .mbCard()
            .accessibilityIdentifier("van-card")
        }
    }

    private var closer: some View {
        Button(action: onClose) { MBIconView(.close, size: 14, color: MB.ink).frame(width: MB.Space.touch, height: MB.Space.touch) }
            .accessibilityLabel("Close")
    }

    private func route(_ r: DeliveryCardRead) -> String {
        let from: String = r.fromName.isEmpty ? "To" : "\(r.fromName) to"
        return r.bothYours ? "\(from) \(r.toName), both yours" : "\(from) \(r.toName)"
    }

    private func clock(_ minute: Int) -> String {
        "\(minute / 60 % 24):\(minute % 60 < 10 ? "0" : "")\(minute % 60)"
    }
}
