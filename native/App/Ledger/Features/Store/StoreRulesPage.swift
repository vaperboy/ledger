import SwiftUI
import Simulation

struct StoreRulesPage: View {
    static let titles: [String] = [
        "You pay with gold",
        "Gold is not real money",
        "The chances are exact",
        "Never the same look twice",
        "Card packs",
        "Grown ups only",
        "Refunds",
        "Event boxes",
        "Bundles",
        "Daily deals",
        "Spend with care",
    ]

    @Environment(GameStore.self) private var store

    var body: some View {
        StorePageFrame(title: "All the rules") {
            StoreHeadline(title: "\(LootBoxInfoContent.rules.count) rules for everyone")
            VStack(alignment: .leading, spacing: MB.Space.s) {
                Text("The chances of a " + BoxKind.grand.title).storeText(.name)
                StoreChanceBar(kind: .grand)
                StoreRowLink(title: "The chances of all boxes", identifier: "store-rules-boxes") { store.push(.storePage(.more)) }
            }
            .padding(MB.Space.m)
            .frame(maxWidth: .infinity, alignment: .leading)
            .storeTile(radius: MBStoreTone.tileRadius)
            ForEach(Array(LootBoxInfoContent.rules.enumerated()), id: \.offset) { (i: Int, rule: String) in
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text("\(i + 1). " + (i < Self.titles.count ? Self.titles[i] : "")).storeText(.name).accessibilityAddTraits(.isHeader)
                    Text(rule).storeText(.note, MBStoreTone.soft)
                }
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .combine)
            }
        }
    }
}
