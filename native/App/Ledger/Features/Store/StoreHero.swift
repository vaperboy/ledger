import SwiftUI
import Simulation
import GameCore

struct StoreHero: View {
    var boxes: [EventBox]
    var next: String?
    var paidAllowed: Bool
    var selected: BoxKind
    var select: (BoxKind) -> Void
    var open: (BoxKind) -> Void
    var see: (BoxKind) -> Void
    var prize: (GoldCosmetic) -> Void
    var info: () -> Void
    var stock: [BoxKind] = []
    var openAll: () -> Void = {}

    static let artHeight: CGFloat = 232
    static let personWidth: CGFloat = 162
    static let chestSize: CGFloat = 84
    static let orbSize: CGFloat = 54
    private static let bleed: CGFloat = 140

    @ObservedObject private var local = ProfileLocal.shared
    @Environment(\.dynamicTypeSize) private var type
    private let session = StoreSession.shared

    private var running: EventSet? { boxes.isEmpty ? nil : EventBoxes.currentSet() }

    var body: some View {
        if let running, !boxes.isEmpty {
            event(running)
        } else {
            quiet
        }
    }

    private var chosen: BoxKind { boxes.contains { $0.kind == selected } ? selected : (boxes.last?.kind ?? selected) }

    private func prizes(_ set: EventSet) -> [GoldCosmetic] {
        set.items.compactMap { (id: String) -> GoldCosmetic? in GoldCosmetics.cosmetic(id) }
            .sorted { (a: GoldCosmetic, b: GoldCosmetic) -> Bool in a.rarity.rank != b.rarity.rank ? a.rarity.rank > b.rarity.rank : a.id < b.id }
    }

    static func orbs(_ all: [GoldCosmetic], worn: GoldCosmetic?) -> [GoldCosmetic] {
        let rest: [GoldCosmetic] = all.filter { $0.id != worn?.id }
        let flairs: [GoldCosmetic] = Array(rest.filter { $0.item.kind == .richListFlair }.prefix(2))
        let ground: [GoldCosmetic] = Array(rest.filter { $0.item.kind == .backdrop || $0.item.kind == .screenBackground }.prefix(1))
        let outfit: [GoldCosmetic] = Array(rest.filter { $0.item.kind == .outfit }.prefix(1))
        let picked: [GoldCosmetic] = flairs + ground + outfit
        let filler: [GoldCosmetic] = rest.filter { (c: GoldCosmetic) -> Bool in !picked.contains { $0.id == c.id } }
        return picked + Array(filler.prefix(max(0, 4 - picked.count)))
    }

    private func event(_ set: EventSet) -> some View {
        let all: [GoldCosmetic] = prizes(set)
        let worn: GoldCosmetic? = all.first { $0.item.kind == .outfit }
        let ground: GoldCosmetic? = all.first { $0.item.kind == .backdrop || $0.item.kind == .screenBackground }
        let accent: Color = MB.swatch(set.colors.first ?? 0xFFC93C)
        let deep: Color = MB.swatch(set.colors.count > 1 ? set.colors[1] : 0x0A1220)
        return VStack(spacing: 0) {
            art(worn: worn, orbs: Self.orbs(all, worn: worn))
                .background(alignment: .top) { scenery(ground: ground, accent: accent, deep: deep) }
            details(set, count: all.count)
                .padding(.horizontal, MB.Space.page)
                .padding(.bottom, MB.Space.xs)
        }
    }

    private func scenery(ground: GoldCosmetic?, accent: Color, deep: Color) -> some View {
        Color.clear
            .frame(height: Self.artHeight + Self.bleed)
            .overlay {
                ZStack {
                    LinearGradient(colors: [deep, MBStoreTone.navy], startPoint: .top, endPoint: .bottom)
                    if let ground {
                        BackdropPicture(reward: ground.item, tall: false, moving: false, crop: ground.item.previewCrop)
                        LinearGradient(stops: [.init(color: MBStoreTone.navy.opacity(0.94), location: 0),
                                               .init(color: MBStoreTone.navy.opacity(0.9), location: 0.34),
                                               .init(color: deep.opacity(0.3), location: 0.55),
                                               .init(color: MBStoreTone.navy.opacity(0.55), location: 0.75),
                                               .init(color: MBStoreTone.navy, location: 1)],
                                       startPoint: .top, endPoint: .bottom)
                    }
                    MBStoreRays(color: accent, size: 620, strength: 0.5)
                    RadialGradient(colors: [accent.opacity(0.55), .clear], center: .center, startRadius: 0, endRadius: 210)
                }
            }
            .clipped()
            .offset(y: -Self.bleed)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    private func art(worn: GoldCosmetic?, orbs: [GoldCosmetic]) -> some View {
        ZStack(alignment: .top) {
            person(worn)
            BoxPicture(kind: chosen, size: Self.chestSize)
                .mbDrop(0.5, radius: 12, y: 10)
                .frame(maxHeight: .infinity, alignment: .bottom)
                .accessibilityHidden(true)
            orb(orbs, 0, .topLeading, side: MBStoreTone.side, top: 14)
            orb(orbs, 1, .topTrailing, side: MBStoreTone.side, top: 28)
            orb(orbs, 2, .topLeading, side: MB.Space.l, top: 96)
            orb(orbs, 3, .topTrailing, side: MB.Space.l, top: 102)
        }
        .frame(height: Self.artHeight)
        .frame(maxWidth: .infinity)
    }

    private func person(_ worn: GoldCosmetic?) -> some View {
        Group {
            if let worn {
                StorePrizeArt(reward: worn.item, width: Self.personWidth, height: Self.personWidth * AvatarArt.aspect)
            } else {
                HalfBodyAvatar(look: local.avatar, width: Self.personWidth)
            }
        }
        .mbGlow(MBStoreTone.ink.opacity(0.35), radius: 18)
        .padding(.top, MB.Space.xs)
        .accessibilityHidden(true)
        .accessibilityIdentifier("store-hero-person")
    }

    @ViewBuilder private func orb(_ orbs: [GoldCosmetic], _ index: Int, _ corner: Alignment, side: CGFloat, top: CGFloat) -> some View {
        if orbs.indices.contains(index) {
            let item: GoldCosmetic = orbs[index]
            let tone: Color = MBRarity(item.rarity).vivid
            Button { MBHaptics.play(.tick); prize(item) } label: {
                StorePrizeArt(reward: item.item, width: Self.orbSize, height: Self.orbSize)
                    .storeTile(fill: MBStoreTone.shelf, edge: tone, glow: true)
            }
            .buttonStyle(MBPressStyle())
            .mbBob(period: 4.2 + Double(index) * 0.4)
            .accessibilityLabel(item.item.title + ", " + item.rarity.title)
            .accessibilityIdentifier("store-prize-" + item.id)
            .padding(.top, top)
            .padding(.horizontal, side)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: corner)
        }
    }

    private func subtitle(_ count: Int) -> String {
        let left: Int = max(0, EventBoxes.nextChangeDay() - EventBoxes.utcDay())
        let time: String = left <= 1 ? "Less than \(RealTimeWords.days(1)) left" : RealTimeWords.daysLeft(left)
        return "\(count) prizes you can only win here. " + time
    }

    private func details(_ set: EventSet, count: Int) -> some View {
        VStack(spacing: MB.Space.s) {
            VStack(spacing: 0) {
                Text(set.title).storeText(.hero).lineLimit(type.isAccessibilitySize ? 3 : 1).minimumScaleFactor(0.6).multilineTextAlignment(.center).accessibilityAddTraits(.isHeader)
                Text(subtitle(count)).storeText(.note, MBStoreTone.soft).multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            StoreTierPicker(kinds: boxes.map(\.kind), selected: chosen, pick: select, identifier: "store-event-")
            openRow(chosen)
            ready
            links
        }
    }

    @ViewBuilder private var ready: some View {
        if !stock.isEmpty {
            StoreReadyBoxes(stock: stock, openAll: openAll, see: see)
        }
    }

    @ViewBuilder private func openRow(_ kind: BoxKind) -> some View {
        if type.isAccessibilitySize {
            stackedOpen(kind)
        } else {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: MB.Space.m) {
                    chances(kind).frame(idealWidth: 112, maxWidth: .infinity, alignment: .leading)
                    openButton(kind).fixedSize(horizontal: true, vertical: false)
                }
                stackedOpen(kind)
            }
        }
    }

    private func stackedOpen(_ kind: BoxKind) -> some View {
        VStack(spacing: MB.Space.s) {
            chances(kind).multilineTextAlignment(.center)
            openButton(kind)
        }
    }

    private func chances(_ kind: BoxKind) -> some View {
        Text(StoreOdds.line(kind))
            .storeText(.note, MBStoreTone.soft)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityIdentifier("store-hero-chances")
    }

    private func openButton(_ kind: BoxKind) -> some View {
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
        .buttonStyle(MBStoreGoldButtonStyle())
        .accessibilityIdentifier("store-hero-open")
    }

    private var links: some View {
        VStack(spacing: MB.Space.xs) {
            linkRow {
                Button("See every prize") { MBHaptics.play(.tick); see(chosen) }
                    .buttonStyle(MBStoreQuietButtonStyle(wide: true, height: MB.Space.touch))
                    .accessibilityIdentifier("store-hero-prizes")
                Button("Odds and rules") { MBHaptics.play(.tick); info() }
                    .buttonStyle(MBStoreQuietButtonStyle(wide: true, height: MB.Space.touch))
                    .accessibilityIdentifier("box-info")
            }
            if let next {
                Text("Next: " + next).storeText(.note, MBStoreTone.faint).accessibilityIdentifier("store-event-next")
            }
        }
    }

    private var linkRow: AnyLayout {
        type.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: MB.Space.s)) : AnyLayout(HStackLayout(spacing: MB.Space.s))
    }

    private var quiet: some View {
        VStack(spacing: MB.Space.s) {
            Text("No event today").storeText(.title).accessibilityAddTraits(.isHeader)
            Text("The everyday boxes are always here.").storeText(.note, MBStoreTone.soft).multilineTextAlignment(.center)
            BoxPicture(kind: quietKind, size: 128)
            StoreTierPicker(kinds: StoreOdds.family(.cabinet), selected: quietKind, pick: select, identifier: "store-quiet-")
            openRow(quietKind)
            ready
            Button("See every prize") { MBHaptics.play(.tick); see(quietKind) }
                .buttonStyle(MBStoreQuietButtonStyle(wide: true, height: MB.Space.touch))
                .accessibilityIdentifier("store-hero-prizes")
        }
        .padding(.horizontal, MB.Space.page)
        .padding(.vertical, MB.Space.l)
        .frame(maxWidth: .infinity)
        .background { MBStoreRays(color: MBStoreTone.gold, size: 520, strength: 0.3) }
    }

    private var quietKind: BoxKind { StoreOdds.family(.cabinet).contains(selected) ? selected : .elite }
}

struct StoreReadyBoxes: View {
    var stock: [BoxKind]
    var openAll: () -> Void
    var see: (BoxKind) -> Void
    private let session = StoreSession.shared
    private static let chip: CGFloat = 44
    @Environment(\.dynamicTypeSize) private var type

    private var total: Int { stock.reduce(0) { (sum: Int, kind: BoxKind) -> Int in sum + session.state.count(kind) } }

    private var line: String { total == 1 ? "1 box ready to open" : "\(total) boxes ready to open" }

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
            openAllButton
        }
        .padding(.horizontal, MB.Space.s)
        .storeTile(radius: MBStoreTone.tileRadius)
    }

    private var openAllButton: some View {
        Button { MBHaptics.play(.tick); openAll() } label: {
            HStack(spacing: MB.Space.xs) {
                Text(line)
                    .storeText(.name)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                MBIconView(.chevron, size: 16, color: MBStoreTone.ink)
            }
            .frame(minHeight: 54)
            .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
        .accessibilityLabel("Open all, " + line)
        .accessibilityIdentifier("store-open-all")
    }

    private func chip(_ kind: BoxKind) -> some View {
        let count: Int = session.state.count(kind)
        return Button { MBHaptics.play(.tick); see(kind) } label: {
            BoxPicture(kind: kind, size: 40)
                .frame(width: Self.chip, height: 54)
                .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
        .accessibilityLabel(kind.title + ", \(count) ready")
        .accessibilityIdentifier("store-stock-" + kind.rawValue)
    }
}
