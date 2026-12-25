import SwiftUI
import Countries
import Simulation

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
    var mark: String = ""
    var caption: String = ""
    var action: () -> Void

    private var glowColor: Color { tint ?? rarity.vivid.opacity(0.7) }

    var body: some View {
        Button { MBHaptics.play(.tick); action() } label: {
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

struct StoreSpotlight: View {
    var deal: StoreDeal
    var was: Int?
    var left: String
    var action: () -> Void
    @ObservedObject private var local = ProfileLocal.shared

    private static let height: CGFloat = 250

    private var reward: SeasonReward { deal.item.item }
    private var rarity: MBRarity { MBRarity(deal.item.rarity) }

    var body: some View {
        Button { MBHaptics.play(.tick); action() } label: {
            VStack(spacing: 0) {
                stage
                    .frame(height: Self.height)
                    .frame(maxWidth: .infinity)
                    .clipped()
                    .overlay(alignment: .topLeading) { StoreLimitedMark(text: left).padding(MB.Space.s) }
                    .mbSheen(cornerRadius: .zero)
                VStack(spacing: MB.Space.s) {
                    VStack(spacing: MB.Space.xxs) {
                        Text(reward.title).storeText(.title).multilineTextAlignment(.center)
                        Text(rarity.title + " \u{00B7} " + reward.kindLabel).storeText(.note, rarity.vivid)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    if let was {
                        HStack(spacing: MB.Space.s) {
                            Text(was.formatted()).storeText(.name, MBStoreTone.faint).strikethrough().monospacedDigit()
                            StoreSaveMark(amount: was - deal.price)
                        }
                    }
                    StoreCoinLabel(lead: "Get it for", amount: deal.price)
                        .storeText(.button, MBStoreTone.goldInk)
                        .frame(maxWidth: .infinity, minHeight: 46)
                        .background(Capsule().fill(LinearGradient(colors: [MBStoreTone.goldHi, MBStoreTone.goldLo], startPoint: .top, endPoint: .bottom)))
                }
                .padding(MB.Space.m)
            }
            .storeTile(edge: rarity.vivid.opacity(0.8), glow: true)
        }
        .buttonStyle(MBPressStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel([reward.title, rarity.title, left, StoreText.gold(deal.price), was.map { "usually " + StoreText.gold($0) } ?? ""].filter { !$0.isEmpty }.joined(separator: ", "))
        .accessibilityAddTraits(.isButton)
    }

    private var stage: some View {
        GeometryReader { (g: GeometryProxy) in
            ZStack(alignment: .bottom) {
                ground(g.size)
                MBStoreRays(color: rarity.vivid, size: 420, strength: 0.4)
                    .frame(maxHeight: .infinity)
                item(g.size)
            }
            .frame(width: g.size.width, height: g.size.height)
        }
        .accessibilityHidden(true)
    }

    @ViewBuilder private func ground(_ size: CGSize) -> some View {
        if let home = SeasonRewards.item(PlayerLook.equippedBackgroundID()) {
            StorePrizeArt(reward: home, width: size.width, height: size.height)
        }
        RadialGradient(colors: [rarity.vivid.opacity(0.45), MBStoreTone.navy.opacity(0.55)], center: .center, startRadius: 0, endRadius: size.width * 0.6)
    }

    @ViewBuilder private func item(_ size: CGSize) -> some View {
        if reward.isWearable {
            HalfBodyAvatar(look: Wearing.look(local.avatar, wearing: reward) ?? local.avatar, width: size.height * 0.86)
        } else if reward.kind == .bankCard {
            BankCardFace(cardID: reward.id, balance: "", digits: "", width: size.width * 0.7, holder: StorePlayer.name)
                .frame(maxHeight: .infinity)
        } else if reward.kind == .screenBackground {
            StoreHomeFrame(backgroundID: reward.id, width: size.height * 0.52, height: size.height * 0.9, ring: MBStoreTone.gold)
                .frame(maxHeight: .infinity)
        } else {
            CosmeticScene(reward: reward)
                .frame(width: size.width * 0.66, height: size.height * 0.8)
                .clipShape(RoundedRectangle(cornerRadius: MBStoreTone.radius, style: .continuous))
                .frame(maxHeight: .infinity)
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
        if let first = deals.first {
            VStack(alignment: .leading, spacing: MB.Space.s) {
                StoreShelfTitle(title: "Today only", ends: ends, line: "New items every day.")
                TimelineView(.periodic(from: .now, by: 60)) { (tl: TimelineViewDefaultContext) in
                    StoreSpotlight(deal: first, was: was(first), left: StoreTimer.text(ends.timeIntervalSince(tl.date)) + " left") { ask(.deal(first)) }
                        .accessibilityIdentifier("store-deal-" + first.id)
                }
                if deals.count > 1 {
                    StoreTileGrid(columns: StoreGrid.columns(count: deals.count - 1, most: 2)) {
                        ForEach(Array(deals.enumerated().dropFirst()), id: \.element.id) { (entry: EnumeratedSequence<[StoreDeal]>.Element) in
                            tile(entry.element, at: entry.offset)
                        }
                    }
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("store-deals")
        }
    }

    private func tile(_ d: StoreDeal, at index: Int) -> some View {
        let tint: Color = MB.swatch(Self.tints[index % Self.tints.count])
        return StoreItemTile(reward: d.item.item, rarity: MBRarity(d.item.rarity), price: d.price, was: was(d), tint: tint, mark: "Today") { ask(.deal(d)) }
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
                        StoreItemTile(reward: p.item.item, rarity: MBRarity(p.item.rarity), price: p.price, mark: "This season") { ask(.limited(p)) }
                            .accessibilityIdentifier("store-season-" + p.id)
                    }
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("store-season")
        }
    }
}
