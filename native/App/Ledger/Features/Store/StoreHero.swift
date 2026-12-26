import SwiftUI
import Simulation
import GameCore

struct StoreHero: View {
    var boxes: [EventBox]
    var paidAllowed: Bool
    var selected: BoxKind
    var select: (BoxKind) -> Void
    var open: (BoxKind) -> Void
    var see: (BoxKind) -> Void
    var openAll: () -> Void
    var openBoxes: () -> Void
    var stock: [BoxKind] = []

    static func artHeight(screen: CGFloat) -> CGFloat { min(340, max(270, screen * 0.4)) }
    static let chestSize: CGFloat = 116
    private static let bleed: CGFloat = 180
    private static let quietHeight: CGFloat = 268
    private static let quietPerson: CGFloat = 190
    private static let quietChestTop: CGFloat = 128

    @ObservedObject private var local = ProfileLocal.shared
    @Environment(\.dynamicTypeSize) private var type
    private let session = StoreSession.shared

    private var running: EventSet? { boxes.isEmpty ? nil : EventBoxes.currentSet() }
    private var chosen: BoxKind { boxes.contains { $0.kind == selected } ? selected : (boxes.last?.kind ?? selected) }
    private var quietKind: BoxKind { StoreOdds.family(.cabinet).contains(selected) ? selected : .elite }
    private var waiting: Int { stock.reduce(0) { (sum: Int, kind: BoxKind) -> Int in sum + session.state.count(kind) } }

    var body: some View {
        VStack(spacing: MB.Space.s) {
            if let running {
                event(running)
                StoreBoxesRow(stock: stock, count: waiting, action: openBoxes)
            } else {
                quiet
                StoreBoxesRow(stock: [], count: 0, action: openBoxes)
            }
        }
        .padding(.horizontal, MB.Space.page)
        .frame(maxWidth: .infinity)
    }

    private func scenery(ground: GoldCosmetic?, accent: Color, deep: Color, height: CGFloat, snow: Bool) -> some View {
        let whole: CGFloat = height + Self.bleed
        return Color.clear
            .frame(height: whole)
            .overlay {
                ZStack {
                    LinearGradient(colors: [deep, MBStoreTone.navy], startPoint: .top, endPoint: .bottom)
                    if let ground {
                        GeometryReader { (g: GeometryProxy) in
                            StorePrizeArt(reward: ground.item, width: g.size.width, height: g.size.height)
                                .frame(width: g.size.width, height: g.size.height)
                                .clipped()
                        }
                        deep.opacity(0.3)
                    }
                    MBStoreRays(color: accent, size: 900, strength: 0.45).offset(y: Self.bleed / 2)
                    LinearGradient(stops: [.init(color: MBStoreTone.navy.opacity(0.6), location: 0),
                                           .init(color: MBStoreTone.navy.opacity(0.1), location: 0.4),
                                           .init(color: MBStoreTone.navy.opacity(0.2), location: 0.7),
                                           .init(color: MBStoreTone.navy, location: 1)], startPoint: .top, endPoint: .bottom)
                    if snow { MBStoreSnow(height: whole) }
                }
            }
            .clipped()
            .padding(.horizontal, -MB.Space.page)
            .offset(y: -Self.bleed)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    private func event(_ set: EventSet) -> some View {
        let all: [GoldCosmetic] = StoreFront.prizes(set)
        let worn: GoldCosmetic? = StoreFront.outfit(all)
        let hall: GoldCosmetic? = StoreFront.hall(all)
        let orbs: [GoldCosmetic] = StoreFront.orbs(all, worn: worn, hall: hall)
        let height: CGFloat = Self.artHeight(screen: UIScreen.main.bounds.height)
        let accent: Color = MB.swatch(set.colors.first ?? 0xFFC93C)
        let deep: Color = MB.swatch(set.colors.count > 1 ? set.colors[1] : 0x0A1220)
        let line: String = StoreFront.eventLine(count: all.count, daysLeft: EventBoxes.nextChangeDay() - EventBoxes.utcDay())
        return VStack(spacing: MB.Space.s) {
            Button { MBHaptics.play(.tick); see(chosen) } label: {
                VStack(spacing: 0) {
                    art(worn: worn, orbs: orbs, height: height)
                    Text(set.title).storeText(.hero)
                        .lineLimit(type.isAccessibilitySize ? 3 : 1)
                        .minimumScaleFactor(0.6)
                    Text(line).storeText(.body, MBStoreTone.soft)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .contentShape(Rectangle())
            }
            .buttonStyle(MBPressStyle())
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(set.title + ". " + line)
            .accessibilityHint("Shows every prize")
            .accessibilityAddTraits(.isButton)
            .accessibilityIdentifier("store-hero-event")
            .background(alignment: .top) {
                scenery(ground: hall, accent: accent, deep: deep, height: height, snow: StoreFront.snows(set.id))
            }
            StoreTierPicker(kinds: boxes.map(\.kind), selected: chosen, pick: select, identifier: "store-event-")
            openRow(chosen)
        }
    }

    private func art(worn: GoldCosmetic?, orbs: [GoldCosmetic], height: CGFloat) -> some View {
        let side: CGFloat = height * 0.23
        return ZStack(alignment: .top) {
            person(worn, width: height * 0.73)
            BoxPicture(kind: chosen, size: Self.chestSize)
                .mbDrop(0.5, radius: 12, y: 10)
                .frame(maxHeight: .infinity, alignment: .bottom)
            orb(orbs, 0, .topLeading, side: side, top: height * 0.03)
            orb(orbs, 1, .topTrailing, side: side, top: height * 0.09)
            orb(orbs, 2, .topLeading, side: side, top: height * 0.42)
            orb(orbs, 3, .topTrailing, side: side, top: height * 0.45)
        }
        .frame(height: height)
        .frame(maxWidth: .infinity)
    }

    private func person(_ worn: GoldCosmetic?, width: CGFloat) -> some View {
        Group {
            if let worn {
                StorePrizeArt(reward: worn.item, width: width, height: width * AvatarArt.aspect)
            } else {
                HalfBodyAvatar(look: local.avatar, width: width)
            }
        }
        .mask(LinearGradient(stops: [.init(color: .black, location: 0.82), .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom))
        .accessibilityHidden(true)
    }

    @ViewBuilder private func orb(_ orbs: [GoldCosmetic], _ index: Int, _ corner: Alignment, side: CGFloat, top: CGFloat) -> some View {
        if orbs.indices.contains(index) {
            let item: GoldCosmetic = orbs[index]
            StorePrizeArt(reward: item.item, width: side, height: side)
                .storeTile(fill: MBStoreTone.shelf, edge: MBRarity(item.rarity).vivid, glow: true)
                .mbBob(period: 4.2 + Double(index) * 0.4)
                .padding(.top, top)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: corner)
        }
    }

    @ViewBuilder private func openRow(_ kind: BoxKind) -> some View {
        if type.isAccessibilitySize {
            stackedOpen(kind)
        } else {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: MB.Space.m) {
                    chances(kind).frame(idealWidth: 112, maxWidth: .infinity, alignment: .leading)
                    openButton(kind, wide: false).fixedSize(horizontal: true, vertical: false)
                }
                stackedOpen(kind)
            }
        }
    }

    private func stackedOpen(_ kind: BoxKind) -> some View {
        VStack(spacing: MB.Space.s) {
            chances(kind).multilineTextAlignment(.center)
            openButton(kind, wide: true)
        }
    }

    private func chances(_ kind: BoxKind) -> some View {
        Text(StoreOdds.line(kind))
            .storeText(.note, MBStoreTone.soft)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityIdentifier("store-hero-chances")
    }

    private func openButton(_ kind: BoxKind, wide: Bool) -> some View {
        let held: Int = session.state.count(kind)
        let xray: Bool = !paidAllowed
        return Button { MBHaptics.play(.tick); xray ? see(kind) : open(kind) } label: {
            if xray {
                Text("See inside first")
            } else if held > 0 {
                Text("Open, you have \(held)")
            } else {
                StoreCoinLabel(lead: "Open for", amount: kind.price)
            }
        }
        .buttonStyle(MBStoreGoldButtonStyle(wide: wide))
        .accessibilityIdentifier("store-hero-open")
    }

    private var quiet: some View {
        VStack(spacing: MB.Space.s) {
            chests
                .background(alignment: .top) {
                    scenery(ground: nil, accent: MBStoreTone.gold, deep: MBStoreTone.raised, height: Self.quietHeight, snow: false)
                }
            quietWords
        }
    }

    private var chests: some View {
        let kinds: [BoxKind] = StoreOdds.family(.cabinet)
        let layout: AnyLayout = type.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: MB.Space.s)) : AnyLayout(HStackLayout(alignment: .top, spacing: MB.Space.xs))
        return ZStack(alignment: .top) {
            person(nil, width: Self.quietPerson)
            layout {
                ForEach(kinds, id: \.self) { (kind: BoxKind) in chest(kind) }
            }
            .padding(.top, Self.quietChestTop)
        }
        .frame(maxWidth: .infinity)
    }

    private func chest(_ kind: BoxKind) -> some View {
        let on: Bool = waiting == 0 && kind == quietKind
        let held: Int = session.state.count(kind)
        return Button { MBHaptics.play(.select); waiting > 0 ? see(kind) : select(kind) } label: {
            VStack(spacing: MB.Space.xxs) {
                BoxPicture(kind: kind, size: 92).mbDrop(0.5, radius: 10, y: 8)
                VStack(spacing: 0) {
                    Text(StoreOdds.tierTitle(kind)).storeText(.name)
                    if held > 0 {
                        Text(held == 1 ? "1 is yours" : "\(held) are yours").storeText(.note, MBStoreTone.gold).lineLimit(1).minimumScaleFactor(0.7)
                    } else {
                        StoreCoinLabel(amount: kind.price).storeText(.note, MBStoreTone.gold)
                    }
                }
                .padding(MB.Space.xs)
                .frame(maxWidth: .infinity)
                .storeTile(fill: on ? MBStoreTone.gold.opacity(0.16) : Color.clear, edge: on ? MBStoreTone.gold : nil, radius: MBStoreTone.tileRadius)
                if waiting > 0 {
                    StoreChanceBar(kind: kind, labels: false)
                    Text("Rare or better " + StoreChances.betterText(kind)).storeText(.note, MBStoreTone.soft)
                        .lineLimit(2).minimumScaleFactor(0.6).multilineTextAlignment(.center)
                }
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
        .accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityIdentifier("store-quiet-" + kind.rawValue)
    }

    @ViewBuilder private var quietWords: some View {
        if waiting > 0 {
            quietTitle(waiting == 1 ? "1 box is waiting for you" : "\(waiting) boxes are waiting for you")
            Text("Or tap one to see its chances and prizes.").storeText(.note, MBStoreTone.soft)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            Button(waiting == 1 ? "Open 1 box" : "Open \(waiting) boxes") { MBHaptics.play(.tick); openAll() }
                .buttonStyle(MBStoreGoldButtonStyle(wide: true))
                .accessibilityIdentifier("store-open-all")
        } else {
            quietTitle("No event today")
            ViewThatFits(in: .horizontal) {
                HStack(spacing: MB.Space.s) { alwaysLine; Spacer(minLength: MB.Space.s); prizesLink }
                VStack(alignment: .leading, spacing: MB.Space.xxs) { alwaysLine; prizesLink }
            }
            StoreChanceBar(kind: quietKind).accessibilityIdentifier("store-hero-chances")
            openButton(quietKind, wide: true)
        }
    }

    private func quietTitle(_ text: String) -> some View {
        Text(text).storeText(.title)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityAddTraits(.isHeader)
    }

    private var alwaysLine: some View {
        Text("These boxes are always here.").storeText(.note, MBStoreTone.soft).fixedSize(horizontal: false, vertical: true)
    }

    private var prizesLink: some View {
        Button { MBHaptics.play(.tick); see(quietKind) } label: {
            HStack(spacing: MB.Space.xs) {
                Text("See every prize").storeText(.name)
                MBIconView(.chevron, size: 12, color: MBStoreTone.faint)
            }
            .frame(minHeight: MB.Space.touch)
            .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
        .accessibilityIdentifier("store-hero-prizes")
    }
}

struct StoreBoxesRow: View {
    var stock: [BoxKind]
    var count: Int
    var action: () -> Void
    @Environment(\.dynamicTypeSize) private var type

    static func line(_ count: Int) -> String {
        switch count {
        case 0: return "All boxes and card packs"
        case 1: return "1 box ready to open"
        default: return "\(count) boxes ready to open"
        }
    }

    var body: some View {
        let shown: [BoxKind] = Array((stock.isEmpty ? StoreOdds.family(.cabinet) : stock).prefix(3))
        return Button { MBHaptics.play(.tick); action() } label: {
            HStack(spacing: MB.Space.s) {
                if !type.isAccessibilitySize {
                    HStack(spacing: -MB.Space.s) {
                        ForEach(shown, id: \.self) { (kind: BoxKind) in BoxPicture(kind: kind, size: 42) }
                    }
                }
                Text(Self.line(count)).storeText(.name)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                MBIconView(.chevron, size: 16, color: MBStoreTone.ink)
            }
            .padding(.horizontal, MB.Space.m)
            .padding(.vertical, MB.Space.xs)
            .frame(minHeight: 54)
            .storeTile(radius: MBStoreTone.tileRadius)
        }
        .buttonStyle(MBPressStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Self.line(count))
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("store-door-boxes")
    }
}

struct StoreReadyBoxes: View {
    var stock: [BoxKind]
    var openAll: () -> Void
    var see: (BoxKind) -> Void
    private let session = StoreSession.shared
    private static let chip: CGFloat = 40
    @Environment(\.dynamicTypeSize) private var type

    private var total: Int { stock.reduce(0) { (sum: Int, kind: BoxKind) -> Int in sum + session.state.count(kind) } }

    private var line: String { total == 1 ? "1 box to open" : "\(total) boxes to open" }

    var body: some View {
        let layout: AnyLayout = type.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: MB.Space.xs)) : AnyLayout(HStackLayout(spacing: MB.Space.s))
        return layout {
            ScrollView(.horizontal) {
                HStack(spacing: 0) {
                    ForEach(stock, id: \.self) { (kind: BoxKind) in chip(kind) }
                }
            }
            .scrollIndicators(.hidden)
            .frame(width: Self.chip * CGFloat(min(stock.count, 3)))
            VStack(alignment: .leading, spacing: 0) {
                Text(line).storeText(.name, MBStoreTone.goldInk)
                Text("Tap one to look").storeText(.note, MBStoreTone.goldInk)
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            Button("Open all") { MBHaptics.play(.tick); openAll() }
                .buttonStyle(MBStoreQuietButtonStyle(height: MB.Space.touch, fill: MBStoreTone.goldInk))
                .accessibilityLabel("Open all, " + line)
                .accessibilityIdentifier("store-open-all")
        }
        .padding(.horizontal, MB.Space.s)
        .padding(.vertical, MB.Space.xs)
        .storeTile(fill: MBStoreTone.gold, radius: MBStoreTone.tileRadius)
    }

    private func chip(_ kind: BoxKind) -> some View {
        let count: Int = session.state.count(kind)
        return Button { MBHaptics.play(.tick); see(kind) } label: {
            BoxPicture(kind: kind, size: 36)
                .frame(width: Self.chip, height: 54)
                .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
        .accessibilityLabel(kind.title + ", \(count) ready")
        .accessibilityIdentifier("store-stock-" + kind.rawValue)
    }
}
