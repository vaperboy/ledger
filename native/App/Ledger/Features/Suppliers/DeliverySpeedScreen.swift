import SwiftUI
import GameCore
import Countries
import Businesses
import Simulation

struct DeliverySpeedScreen: View {
    @Environment(GameStore.self) var store
    @Environment(\.dismiss) private var dismiss
    var companyID: Int
    var good: String
    var sellerID: String
    @State private var picked: DeliverySpeed?

    var body: some View {
        let id = GoodID(rawValue: good)
        if let e = store.engine, let co = e.state.company(companyID), let profile = e.supplierProfile(sellerID: sellerID, good: id),
           let row = e.supplierGoods(companyID: companyID).first(where: { (r: SupplierGoodRow) -> Bool in r.good == id }) {
            let options: [DeliveryOptionRead] = e.deliveryOptions(companyID: companyID, good: id, sellerID: sellerID)
            let selected: DeliveryOptionRead? = options.first { (o: DeliveryOptionRead) -> Bool in o.speed == picked } ?? options.first { (o: DeliveryOptionRead) -> Bool in o.chosen }
            let cur: Currency = e.currency(for: co)
            MBScroll {
                VStack(alignment: .leading, spacing: MB.Space.l) {
                    HStack(spacing: MB.Space.m) {
                        SupplierGoodPicture(good: id, name: row.name, size: 84)
                        VStack(alignment: .leading, spacing: MB.Space.xxs) {
                            Text(profile.name).mbText(.screenTitle, color: MB.inkBright).lineLimit(2).minimumScaleFactor(0.8)
                            Text(origin(row.name, profile)).mbText(.body, color: MB.ink)
                        }
                    }
                    HStack(alignment: .firstTextBaseline) {
                        Text("Delivery speed").mbText(.cardTitle).accessibilityAddTraits(.isHeader)
                        Spacer(minLength: MB.Space.s)
                        Text("Used for every delivery").mbText(.caption, color: MB.inkSoft)
                    }
                    VStack(spacing: MB.Space.s) {
                        ForEach(options) { (o: DeliveryOptionRead) in
                            MBChoiceRow(title: DeliveryWords.speed(o.speed), subtitle: DeliveryWords.arrives(days: o.days),
                                        trailing: DeliveryMoney.text(o.perDelivery, cur) + " a delivery", selected: o.speed == selected?.speed) { picked = o.speed }
                                .accessibilityIdentifier("delivery-speed-\(o.speed.rawValue)")
                        }
                    }
                    if let selected {
                        HStack(alignment: .top, spacing: MB.Space.m) {
                            DeliveryFigure(value: DeliveryMoney.text(selected.perDelivery * 52 / 12, cur), label: "delivery a month")
                            DeliveryFigure(value: "4", label: "deliveries a month")
                            DeliveryFigure(value: DeliveryWords.days(e.supplyOutlook(companyID: companyID)?.lines.first { $0.good == row.good }?.runsOutInDays ?? row.daysOfStock), label: "of \(row.name.lowercased()) left")
                        }
                        .mbCard()
                        Text("Delivery is part of the price. Change it here whenever you like. Trips already on the road are not changed.")
                            .mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                        MBConfirmButton(title: "Use \(DeliveryWords.speed(selected.speed).lowercased())", doneTitle: "Saved", identifier: "delivery-speed-use") { use(selected.speed) }
                            .direct()
                    } else {
                        MBEmptyState.nothingYet(title: "This supplier has one way of delivering.")
                    }
                }
                .padding(.horizontal, MB.Space.page)
                .padding(.bottom, MB.Space.l)
            }
            .accessibilityIdentifier("delivery-speed")
            .mbScreen(title: "Supplier", subtitle: co.name)
        } else {
            MBEmptyState(drawing: .emptySupply, title: "This supplier is not selling right now.", actionTitle: "Back", action: { dismiss() })
                .frame(maxWidth: .infinity, minHeight: 360)
                .mbScreen(title: "Supplier")
        }
    }

    private func origin(_ good: String, _ p: SupplierProfile) -> String {
        if p.source == .government { return "\(good), imported" }
        let place: String = p.cityName.isEmpty ? p.countryName : p.cityName
        return place.isEmpty ? good : "\(good), from \(place)"
    }

    private func use(_ speed: DeliverySpeed) {
        let seller: String = sellerID
        store.act { (e: inout GameEngine) in e.setDeliverySpeed(sellerID: seller, speed) }
        dismiss()
    }
}
