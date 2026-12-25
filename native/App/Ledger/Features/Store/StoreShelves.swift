import SwiftUI
import Countries
import Simulation
import GameCore

struct StoreShelfTitle: View {
    var title: String
    var note: String = ""
    var ends: Date? = nil
    var line: String = ""

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.xxs) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: MB.Space.s) { name; Spacer(minLength: MB.Space.s); side }
                VStack(alignment: .leading, spacing: MB.Space.xs) { name; side }
            }
            if !line.isEmpty { Text(line).storeText(.note, MBStoreTone.soft).fixedSize(horizontal: false, vertical: true) }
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
                Text(StoreTimer.long(ends.timeIntervalSince(tl.date)) + " left").storeText(.body, MBStoreTone.urgent)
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
    var mark: String = ""
    var caption: String = ""
    var action: (() -> Void)?

    private var glowColor: Color { tint ?? rarity.vivid.opacity(0.7) }

    @ViewBuilder var body: some View {
        if let action {
            Button { MBHaptics.play(.tick); action() } label: { face }
                .buttonStyle(MBPressStyle())
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(spoken)
                .accessibilityAddTraits(.isButton)
        } else {
            face
        }
    }

    private var face: some View {
        VStack(spacing: 0) {
            ZStack {
                RadialGradient(colors: [glowColor, MBStoreTone.shelf], center: UnitPoint(x: 0.5, y: 0.38), startRadius: 0, endRadius: 120)
                StoreTileArt(reward: reward)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 150)
            .clipped()
            .overlay(alignment: .topLeading) {
                if !mark.isEmpty { StoreLimitedMark(text: mark).padding(MB.Space.xs) }
            }
            VStack(alignment: .leading, spacing: MB.Space.xs) {
                Text(reward.title).storeText(.note).lineLimit(2, reservesSpace: true).multilineTextAlignment(.leading)
                if !caption.isEmpty { Text(caption).storeText(.note, MBStoreTone.faint).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true) }
                prices
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(MB.Space.s)
        }
        .storeTile()
    }

    private var prices: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: MB.Space.xs) { MBCoin(size: 16); now; before }
            VStack(alignment: .leading, spacing: 0) { HStack(spacing: MB.Space.xs) { MBCoin(size: 16); now }; before }
            VStack(alignment: .leading, spacing: 0) { MBCoin(size: 16); now; before }
        }
    }

    private var now: some View { Text(price.whole).storeText(.name).monospacedDigit().fixedSize() }

    @ViewBuilder private var before: some View {
        if let was { Text(was.whole).storeText(.note, MBStoreTone.faint).strikethrough().monospacedDigit().fixedSize() }
    }

    private var spoken: String {
        let base: String = [reward.title, rarity.title, mark, caption, StoreText.gold(price)].filter { !$0.isEmpty }.joined(separator: ", ")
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

struct StoreTileArt: View {
    var reward: SeasonReward

    var body: some View {
        GeometryReader { (g: GeometryProxy) in
            art(g.size)
                .frame(width: g.size.width, height: g.size.height, alignment: reward.isWearable ? .bottom : .center)
                .clipped()
        }
        .accessibilityHidden(true)
    }

    @ViewBuilder private func art(_ size: CGSize) -> some View {
        if reward.isWearable {
            let width: CGFloat = min(size.width * 1.08, size.height / 1.04)
            StorePrizeArt(reward: reward, width: width, height: min(size.height, width * AvatarArt.aspect))
        } else if reward.kind == .bankCard {
            let width: CGFloat = min(size.width * 0.9, size.height * 1.4)
            BankCardFace(cardID: reward.id, balance: "", digits: "", width: width, holder: StorePlayer.name)
        } else if reward.kind == .screenBackground && size.height >= 120 {
            ZStack {
                StorePrizeArt(reward: reward, width: size.width, height: size.height)
                StoreHomeFrame(backgroundID: reward.id, width: size.height * 0.5, height: size.height * 0.86, ring: MBStoreTone.ink)
            }
        } else if reward.kind == .backdrop {
            CosmeticScene(reward: reward)
                .frame(width: size.width, height: size.height)
        } else {
            StorePrizeArt(reward: reward, width: size.width, height: size.height)
        }
    }
}

struct StoreTileGrid<Content: View>: View {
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
    var open: ((String) -> Void)?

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
        let show: (() -> Void)? = open == nil ? nil : { open?(d.item.id) }
        return StoreItemTile(reward: d.item.item, rarity: MBRarity(d.item.rarity), price: d.price, was: was(d), tint: tint, action: show)
            .accessibilityIdentifier("store-deal-" + d.id)
    }
}
struct StorePicksShelf: View {
    var picks: [SeasonPick]
    var daysLeft: Int
    var open: (String) -> Void

    var body: some View {
        if !picks.isEmpty {
            VStack(alignment: .leading, spacing: MB.Space.s) {
                StoreShelfTitle(title: "Season picks", note: RealTimeWords.daysLeft(daysLeft))
                StoreTileGrid(columns: StoreGrid.columns(count: picks.count, most: 3)) {
                    ForEach(picks) { (p: SeasonPick) in
                        StoreItemTile(reward: p.item.item, rarity: MBRarity(p.item.rarity), price: p.price, mark: "This season") { open(p.item.id) }
                            .accessibilityIdentifier("store-season-" + p.id)
                    }
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("store-season")
        }
    }
}
