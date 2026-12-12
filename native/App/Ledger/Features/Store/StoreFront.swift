import SwiftUI
import Simulation

enum StoreRow: String, CaseIterable, Hashable {
    case featured, deals, bundles, gold, boxes, pass

    init?(target: String) {
        switch target {
        case "store-offer", "store-plans": self = .pass
        case "store-boxes": self = .boxes
        case "store-gold": self = .gold
        case "store-shelf": self = .deals
        default: return nil
        }
    }
}

struct StoreBanner: View {
    var deal: StoreDeal
    var ends: Date
    var buy: () -> Void

    var body: some View {
        StoreOfferCard(title: deal.item.item.title, fact: "\(deal.percent)% off, was \(deal.basePrice.formatted()) gold", tag: "Deal of the day") {
            HStack(spacing: MB.Space.m) {
                StoreScene(item: deal.item)
                    .frame(width: 96, height: 96)
                    .clipShape(RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous))
                TimelineView(.periodic(from: .now, by: 60)) { (tl: TimelineViewDefaultContext) in
                    Text("Ends in " + StoreTimer.text(ends.timeIntervalSince(tl.date))).mbText(.caption, color: MB.inkSoft)
                }
            }
        } actions: {
            Button { MBHaptics.play(.tick); buy() } label: {
                HStack(spacing: MB.Space.snug) {
                    MBIconView(.coin, size: 14, color: MB.brassPale)
                    Text(deal.price.formatted()).monospacedDigit()
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(MBSecondaryButtonStyle(size: .regular, onGold: true))
            .accessibilityIdentifier("store-banner-buy")
        }
        .storeShine()
        .accessibilityIdentifier("store-banner")
    }
}

struct StoreDealsSection: View {
    var deals: [StoreDeal]
    var ends: Date
    var ask: (GoldGood) -> Void

    var body: some View {
        if !deals.isEmpty {
            VStack(alignment: .leading, spacing: MB.Space.s) {
                StoreSectionHeader(title: "Daily deals", ends: ends)
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: MB.Space.gutter), count: max(2, deals.count)), spacing: MB.Space.gutter) {
                    ForEach(Array(deals.enumerated()), id: \.element.id) { (i: Int, d: StoreDeal) in
                        StoreCard(name: d.item.item.title, fact: "\(d.percent)% off, was \(d.basePrice.formatted())", rarity: MBRarity(d.item.rarity), art: .cover(aspect: 0.86), flat: true,
                                  price: StorePricePill(gold: d.price), action: { ask(.deal(d)) }) {
                            StoreScene(item: d.item)
                        }
                        .storeShine(delay: Double(i) * 0.6)
                        .accessibilityIdentifier("store-deal-" + d.id)
                    }
                }
            }
            .accessibilityIdentifier("store-deals")
        }
    }
}

struct StoreSeasonSection: View {
    var picks: [SeasonPick]
    var daysLeft: Int
    var ask: (GoldGood) -> Void

    var body: some View {
        if !picks.isEmpty {
            VStack(alignment: .leading, spacing: MB.Space.s) {
                StoreSectionHeader(title: "Season picks", note: daysLeft == 1 ? "1 day left" : "\(daysLeft) days left")
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: MB.Space.gutter), count: 2), spacing: MB.Space.gutter) {
                    ForEach(Array(picks.enumerated()), id: \.element.id) { (i: Int, p: SeasonPick) in
                        StoreCard(name: p.item.item.title, fact: p.item.item.kindLabel, rarity: MBRarity(p.item.rarity), art: .cover(aspect: 1.2), flat: true,
                                  price: StorePricePill(gold: p.price), action: { ask(.limited(p)) }) {
                            StoreScene(item: p.item)
                        }
                        .storeShine(delay: Double(i) * 0.5)
                        .accessibilityIdentifier("store-season-" + p.id)
                    }
                }
            }
            .accessibilityIdentifier("store-season")
        }
    }
}

struct StoreSetsSection: View {
    var starter: StarterPack?
    var sets: [ItemBundle]
    var ask: (GoldGood) -> Void

    var body: some View {
        if let starter {
            StoreCard(size: .wide, name: "Starter pack", fact: StorePurchase.boxText(starter) + ", \(starter.percent)% off, was \(starter.singlesPrice.formatted())", tag: "One per player",
                      price: StorePricePill(gold: starter.price), action: { ask(.starter(starter)) }) {
                BoxPicture(kind: starter.boxes.first?.kind ?? .cabinet, size: 64)
            }
            .storeShine()
            .accessibilityIdentifier("store-starter")
        }
        if !sets.isEmpty {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: MB.Space.gutter), count: 2), spacing: MB.Space.gutter) {
                ForEach(Array(sets.enumerated()), id: \.element.id) { (i: Int, b: ItemBundle) in
                    StoreCard(name: b.title, fact: setFact(b), price: StorePricePill(gold: b.price), action: { ask(.itemSet(b)) }) {
                        SetPicture(items: b.items)
                    }
                    .storeShine(delay: Double(i) * 0.7)
                    .accessibilityIdentifier("store-set-" + b.id)
                }
            }
        }
    }

    private func setFact(_ b: ItemBundle) -> String {
        let count: String = b.items.count == GoldDeals.bundleSize ? "\(b.items.count) items" : "\(b.items.count) items you do not have"
        return count + ", \(b.percent)% off, was \(b.singlesPrice.formatted())"
    }
}

private struct SetPicture: View {
    var items: [GoldCosmetic]

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.fixed(30), spacing: MB.Space.xs), count: 2), spacing: MB.Space.xs) {
            ForEach(items.prefix(4)) { (c: GoldCosmetic) in
                StoreScene(item: c)
                    .frame(width: 30, height: 30)
                    .clipShape(RoundedRectangle(cornerRadius: MB.Radius.thumb, style: .continuous))
            }
        }
        .frame(width: 64, height: 64)
    }
}

struct StoreScene: View {
    var item: GoldCosmetic

    var body: some View {
        if item.item.kind == .backdrop, let source = CosmeticArt.source(item.item) {
            Color.clear
                .overlay {
                    GeometryReader { (g: GeometryProxy) in
                        ArtLoaded(source: source, size: g.size) { phase in
                            if let picture = phase.image {
                                picture.resizable().scaledToFill().frame(width: g.size.width, height: g.size.height).clipped().accessibilityHidden(true)
                            } else {
                                ArtPlaceholder(shape: .rounded(0)).frame(width: g.size.width, height: g.size.height).accessibilityHidden(true)
                            }
                        }
                        .frame(width: g.size.width, height: g.size.height)
                        .clipped()
                        .accessibilityHidden(true)
                    }
                }
                .clipped()
                .accessibilityHidden(true)
        } else {
            CosmeticScene(reward: item.item, rarity: MBRarity(item.rarity))
        }
    }
}
