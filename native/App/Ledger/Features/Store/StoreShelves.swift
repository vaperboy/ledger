import SwiftUI
import Countries
import Simulation

struct StoreShelfTitle: View {
    var title: String
    var note: String = ""
    var ends: Date? = nil

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: MB.Space.s) { name; Spacer(minLength: MB.Space.s); side }
            VStack(alignment: .leading, spacing: MB.Space.xs) { name; side }
        }
    }

    private var name: some View {
        Text(title).storeText(.section)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
    }

    @ViewBuilder private var side: some View {
        if let ends {
            TimelineView(.periodic(from: .now, by: 60)) { (tl: TimelineViewDefaultContext) in
                Text(StoreTimer.text(ends.timeIntervalSince(tl.date)) + " left").storeText(.body, MBStoreTone.urgent)
            }
        } else if !note.isEmpty {
            Text(note).storeText(.body, MBStoreTone.urgent)
        }
    }
}

struct StoreItemTile: View {
    var reward: SeasonReward
    var rarity: MBRarity
    var price: Int
    var was: Int? = nil
    var tint: Color? = nil
    var action: () -> Void

    private var glowColor: Color { tint ?? rarity.vivid.opacity(0.7) }

    var body: some View {
        Button { MBHaptics.play(.tick); action() } label: {
            VStack(spacing: 0) {
                ZStack {
                    RadialGradient(colors: [glowColor, MBStoreTone.shelf], center: UnitPoint(x: 0.5, y: 0.38), startRadius: 0, endRadius: 104)
                    ViewThatFits(in: .horizontal) {
                        StorePrizeArt(reward: reward, width: 108, height: 118)
                        StorePrizeArt(reward: reward, width: 84, height: 96)
                    }
                    .padding(.top, MB.Space.m)
                    .frame(maxHeight: .infinity, alignment: .bottom)
                }
                .frame(maxWidth: .infinity)
                .frame(height: 134)
                VStack(alignment: .leading, spacing: MB.Space.xs) {
                    Text(reward.title).storeText(.note).lineLimit(2, reservesSpace: true).multilineTextAlignment(.leading)
                    prices
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(MB.Space.s)
            }
            .storeTile()
        }
        .buttonStyle(MBPressStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
        .accessibilityAddTraits(.isButton)
    }

    private var prices: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: MB.Space.xs) { MBCoin(size: 16); now; before }
            VStack(alignment: .leading, spacing: 0) { HStack(spacing: MB.Space.xs) { MBCoin(size: 16); now }; before }
            VStack(alignment: .leading, spacing: 0) { MBCoin(size: 16); now; before }
        }
    }

    private var now: some View { Text(price.formatted()).storeText(.name).monospacedDigit().fixedSize() }

    @ViewBuilder private var before: some View {
        if let was { Text(was.formatted()).storeText(.note, MBStoreTone.faint).strikethrough().monospacedDigit().fixedSize() }
    }

    private var spoken: String {
        let base: String = reward.title + ", " + rarity.title + ", " + StoreText.gold(price)
        guard let was else { return base }
        return base + ", usually " + StoreText.gold(was)
    }
}

enum StoreGrid {
    static func columns(count: Int, most: Int) -> Int {
        guard count > 1 else { return 1 }
        return count % most == 1 ? 2 : min(count, most)
    }
}

private struct StoreTileGrid<Content: View>: View {
    var columns: Int
    @ViewBuilder var content: () -> Content
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        let count: Int = type.isAccessibilitySize ? 1 : columns
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: MBStoreTone.gap, alignment: .top), count: count), spacing: MBStoreTone.gap) {
            content()
        }
    }
}

struct StoreTodayShelf: View {
    private static let tints: [UInt32] = [0xC98A3A, 0xD9603F, 0x2E9A72]
    var deals: [StoreDeal]
    var ends: Date
    var ask: (GoldGood) -> Void

    private func was(_ d: StoreDeal) -> Int? {
        guard d.item.source == .store, d.basePrice > d.price, StoreRotation.price(d.item) == d.basePrice else { return nil }
        return d.basePrice
    }

    var body: some View {
        if !deals.isEmpty {
            VStack(alignment: .leading, spacing: MB.Space.s) {
                StoreShelfTitle(title: "Today only", ends: ends)
                StoreTileGrid(columns: StoreGrid.columns(count: deals.count, most: 3)) {
                    ForEach(Array(deals.enumerated()), id: \.element.id) { (entry: EnumeratedSequence<[StoreDeal]>.Element) in
                        tile(entry.element, at: entry.offset)
                    }
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("store-deals")
        }
    }

    private func tile(_ d: StoreDeal, at index: Int) -> some View {
        let tint: Color = MB.swatch(Self.tints[index % Self.tints.count])
        return StoreItemTile(reward: d.item.item, rarity: MBRarity(d.item.rarity), price: d.price, was: was(d), tint: tint) { ask(.deal(d)) }
            .accessibilityIdentifier("store-deal-" + d.id)
    }
}

struct StorePicksShelf: View {
    var picks: [SeasonPick]
    var daysLeft: Int
    var ask: (GoldGood) -> Void

    var body: some View {
        if !picks.isEmpty {
            VStack(alignment: .leading, spacing: MB.Space.s) {
                StoreShelfTitle(title: "Season picks", note: daysLeft == 1 ? "1 day left" : "\(daysLeft) days left")
                StoreTileGrid(columns: StoreGrid.columns(count: picks.count, most: 3)) {
                    ForEach(picks) { (p: SeasonPick) in
                        StoreItemTile(reward: p.item.item, rarity: MBRarity(p.item.rarity), price: p.price) { ask(.limited(p)) }
                            .accessibilityIdentifier("store-season-" + p.id)
                    }
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("store-season")
        }
    }
}

struct StoreBundleRow<Picture: View>: View {
    var name: String
    var fact: String
    var counter: String = ""
    var price: Int
    var back: String? = nil
    var action: () -> Void
    @ViewBuilder var picture: () -> Picture
    @Environment(GameStore.self) private var store

    var body: some View {
        Button(action: tap) {
            HStack(spacing: MB.Space.l) {
                picture().frame(width: 56, height: 52).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(name).storeText(.name)
                    Text(fact).storeText(.note, MBStoreTone.soft)
                    if let back { Text(back).storeText(.note, MBStoreTone.urgent) }
                    if back == nil && !counter.isEmpty { Text(counter).storeText(.note, MBStoreTone.faint) }
                    HStack(spacing: MB.Space.xs) {
                        MBCoin(size: 16)
                        Text(price.formatted()).storeText(.name, MBStoreTone.gold).monospacedDigit()
                    }
                }
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .padding(MB.Space.m)
            .storeTile()
            .saturation(back == nil ? 1 : 0.3)
        }
        .buttonStyle(MBPressStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel([name, fact, back.map { "Sold out, " + $0 } ?? counter, StoreText.gold(price)].filter { !$0.isEmpty }.joined(separator: ", "))
        .accessibilityAddTraits(.isButton)
    }

    private func tap() {
        if let back {
            MBHaptics.play(.refuse)
            store.tell("", "Sold out. " + back + ".", tone: "warn")
        } else {
            MBHaptics.play(.tick)
            action()
        }
    }
}

struct StoreBundleShelf: View {
    var starter: StarterPack?
    var sets: [ItemBundle]
    var bundles: [BundleSummary]
    var ask: (GoldGood) -> Void

    var body: some View {
        if starter != nil || !sets.isEmpty || !bundles.isEmpty {
            VStack(alignment: .leading, spacing: MB.Space.s) {
                StoreShelfTitle(title: "Bundles")
                if let starter { starterRow(starter) }
                ForEach(sets) { (b: ItemBundle) in setRow(b) }
                ForEach(bundles) { (b: BundleSummary) in boxRow(b) }
            }
        }
    }

    private func off(_ percent: Int, was: Int) -> String {
        Figures.percentPoints(Double(percent), decimals: 0) + " less than buying one by one (" + was.formatted() + ")"
    }

    private func starterRow(_ s: StarterPack) -> some View {
        StoreBundleRow(name: "Starter pack", fact: StorePurchase.boxText(s) + ". " + off(s.percent, was: s.singlesPrice) + ". One per player.",
                       price: s.price, action: { ask(.starter(s)) }) {
            BoxPicture(kind: s.boxes.first?.kind ?? .cabinet, size: 50)
        }
        .accessibilityIdentifier("store-starter")
    }

    private func setRow(_ b: ItemBundle) -> some View {
        let count: String = b.items.count == GoldDeals.bundleSize ? "\(b.items.count) items" : "\(b.items.count) items you do not have"
        return StoreBundleRow(name: b.title, fact: count + ". " + off(b.percent, was: b.singlesPrice), price: b.price, action: { ask(.itemSet(b)) }) {
            LazyVGrid(columns: Array(repeating: GridItem(.fixed(26), spacing: MB.Space.xxs), count: 2), spacing: MB.Space.xs) {
                ForEach(b.items.prefix(4)) { (c: GoldCosmetic) in
                    StorePrizeArt(reward: c.item, width: 26, height: 24)
                        .clipShape(RoundedRectangle(cornerRadius: MB.Radius.thumb, style: .continuous))
                }
            }
        }
        .accessibilityIdentifier("store-set-" + b.id)
    }

    private func boxRow(_ s: BundleSummary) -> some View {
        let b: BoxBundle = s.bundle
        return StoreBundleRow(name: s.title, fact: s.fact + " than single boxes", counter: s.counter, price: b.price, back: s.back, action: { ask(.boxBundle(b)) }) {
            BoxPicture(kind: b.kind, size: 50)
        }
        .accessibilityIdentifier("store-bundle-" + b.id)
    }
}
