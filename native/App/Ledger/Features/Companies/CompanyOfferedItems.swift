import SwiftUI
import GameCore
import Businesses
import Simulation

struct OfferedItemsSection: View {
    @Environment(GameStore.self) var store
    var companyID: Int
    var choices: [SalesItemChoice]
    var service: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text(service ? "Services you offer" : "Products you offer").mbText(.overline, color: MB.inkSoft)
            VStack(spacing: 0) {
                ForEach(Array(choices.enumerated()), id: \.element.id) { (i: Int, c: SalesItemChoice) in
                    if i > 0 { MBHairline().padding(.leading, MBRowMetrics.separatorInset) }
                    MBRow(title: c.name, trailing: { MBSwitch(isOn: binding(c), label: c.name) })
                        .accessibilityIdentifier("offer-item-\(c.id)")
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .mbCard()
        }
        .accessibilityIdentifier("offered-items")
    }

    private func binding(_ c: SalesItemChoice) -> Binding<Bool> {
        Binding(get: { c.isOffered }, set: { (on: Bool) in
            _ = store.act { (e: inout GameEngine) -> SettingResult in e.setItemOffered(companyID: companyID, itemID: c.id, on: on) }
        })
    }
}
