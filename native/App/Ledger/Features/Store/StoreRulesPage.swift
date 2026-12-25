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

    static let rules: [String] = [
        "Boxes are opened with gold. Gold is bought with real money through the App Store: the price is shown and you confirm before anything is charged.",
        "Gold has no cash value and cannot be cashed out. It can buy in-game money in the Store. A box can also hold a cash prize in the game's money, paid into your account, and numbered artifacts you can sell at once or at auction for cash.",
        "These are the exact odds used for every opening, and they do not change with how much you spend. One rule works in your favour: when nine paid boxes in a row hold nothing rare or better, the tenth is guaranteed to.",
        "A cosmetic you already own is replaced by an artifact of the same rarity, so no opening is wasted.",
        "Card packs hold only profile cards and company cards. Cards are numbered like artifacts, can be sold at auction, and a company card is used by one company at a time. A pricier pack has a better chance of rare, epic and animated cards. The odds above are exact and do not change with how much you spend.",
        "Loot boxes are for players aged 18 or older, which you confirmed when you accepted the terms. Paid boxes are not sold where the law restricts them.",
        "Refunds for gold purchases follow Apple's refund policy and the consumer law where you live.",
        "The event boxes change every two weeks. Their epic and legendary items come only from that box, never from other boxes, the daily deals or the pass.",
        "A bundle's boxes are opened one by one right after buying it; any you leave wait in your stock.",
        "Daily deals change every day. Season Pass items are never sold there; the pass is the only way to get them.",
        "Spend only what you are comfortable with.",
    ]

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        StorePageFrame(title: "All the rules") {
            StoreHeadline(title: "\(Self.rules.count) rules for everyone")
            VStack(alignment: .leading, spacing: MB.Space.s) {
                Text("The chances of a " + BoxKind.grand.title).storeText(.name)
                StoreChanceBar(kind: .grand)
                StoreRowLink(title: "The chances of all boxes", identifier: "store-rules-boxes") { dismiss() }
            }
            .padding(MB.Space.m)
            .frame(maxWidth: .infinity, alignment: .leading)
            .storeTile(radius: MBStoreTone.tileRadius)
            ForEach(Array(Self.rules.enumerated()), id: \.offset) { (i: Int, rule: String) in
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
