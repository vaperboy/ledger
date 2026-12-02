import SwiftUI
import Simulation

struct LootInfoButton: View {
    var action: () -> Void

    var body: some View {
        MBRoundButton(icon: .info, label: "Odds and rules", size: 32) { MBHaptics.play(.tick); action() }
            .frame(width: 44, height: 44)
            .accessibilityIdentifier("box-info")
    }
}

struct LootBoxInfoSheet: View {
    var kind: BoxKind
    var others: [BoxKind] = []

    var body: some View {
        ScrollView {
            LootBoxInfoContent(kind: kind, others: others)
                .padding(.horizontal, PopupLayout.inset).padding(.bottom, PopupLayout.inset)
        }
    }
}

struct LootBoxInfoContent: View {
    var kind: BoxKind
    var others: [BoxKind] = []
    private let session = StoreSession.shared

    static let rules: [String] = [
        "Boxes are opened with gold. Gold is bought with real money through the App Store: the price is shown and you confirm before anything is charged.",
        "Gold has no cash value and cannot be cashed out. It can buy in-game money in the Store. A box can also hold a cash prize in the game's money, paid into your personal account, and numbered artifacts you can sell at once or at auction for cash.",
        "These are the exact odds used for every opening. They do not change with how much you spend or how often you open.",
        "A cosmetic you already own is replaced by an artifact of the same rarity, so no opening is wasted.",
        "Card packs hold only profile cards and company cards. Cards are numbered like artifacts, can be sold at auction, and a company card is used by one company at a time. A pricier pack has a better chance of rare, epic and animated cards. The odds above are exact and do not change with how much you spend.",
        "Loot boxes are for players aged 18 or older, which you confirmed when you accepted the terms. Ledger is not offered in regions where the law restricts them.",
        "Refunds for gold purchases follow Apple's refund policy and the consumer law where you live.",
        "The event boxes change every two weeks. Their epic and legendary items come only from that box, never from other boxes, the shelf or the pass.",
        "A bundle's boxes are opened one by one right after buying it; any you leave wait in your stock.",
        "Today's shelf changes every day. Battle Pass items are never sold there; the pass is the only way to get them.",
        "Spend only what you are comfortable with.",
    ]

    /// The items found only in this event box, rarest first.
    private var exclusives: [Unlockable] {
        let ids: [String] = EventBoxes.box(kind)?.items ?? []
        return ids.compactMap { (id: String) -> GoldCosmetic? in GoldCosmetics.cosmetic(id) ?? EventBoxes.cosmetics.first { $0.id == id } }
            .sorted { (a: GoldCosmetic, b: GoldCosmetic) -> Bool in a.rarity.rank != b.rarity.rank ? a.rarity.rank > b.rarity.rank : a.item.title < b.item.title }
            .map { (c: GoldCosmetic) -> Unlockable in Unlockable(c) }
    }

    @State private var rulesOpen = false

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.l) {
            VStack(alignment: .leading, spacing: MB.Space.s) {
                Text("Odds, \(kind.title)").mbText(.cardTitle)
                BoxOddsTable(kind: kind)
            }
            if !exclusives.isEmpty {
                VStack(alignment: .leading, spacing: MB.Space.s) {
                    Text("Only in this box").mbText(.cardTitle)
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 56), spacing: MB.Space.s)], alignment: .leading, spacing: MB.Space.s) {
                        ForEach(Array(exclusives.enumerated()), id: \.offset) { (_: Int, it: Unlockable) in RewardThumb(item: it, size: 56) }
                    }
                }
            }
            ForEach(others, id: \.self) { (other: BoxKind) in
                VStack(alignment: .leading, spacing: MB.Space.s) {
                    Text("Odds, \(other.title)").mbText(.cardTitle)
                    BoxOddsTable(kind: other)
                }
            }
            VStack(alignment: .leading, spacing: MB.Space.s) {
                Text("What a box is worth").mbText(.cardTitle)
                BoxWorthText(kind: kind)
                if kind.isPaid {
                    Text(session.state.pity.text).mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                }
            }
            VStack(alignment: .leading, spacing: 0) {
                Button {
                    MBHaptics.play(.tick)
                    withAnimation(MBMotion.enter) { rulesOpen.toggle() }
                } label: {
                    MBRow(title: "All rules") {
                        MBIconView(.chevron, size: 14, color: MB.inkFaint).rotationEffect(.degrees(rulesOpen ? 90 : 0))
                    }
                }
                .buttonStyle(MBRowButtonStyle())
                .accessibilityValue(rulesOpen ? "Expanded" : "Collapsed")
                if rulesOpen {
                    VStack(alignment: .leading, spacing: MB.Space.m) {
                        ForEach(Array(Self.rules.enumerated()), id: \.offset) { (_: Int, line: String) in
                            Text(line).mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .padding(.bottom, MB.Space.m)
                    .transition(.opacity)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .mbCard(lift: .flat)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
