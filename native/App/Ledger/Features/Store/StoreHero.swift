import SwiftUI
import Simulation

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

    private static let artHeight: CGFloat = 372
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

    private func orbs(_ all: [GoldCosmetic], worn: GoldCosmetic?) -> [GoldCosmetic] {
        let rest: [GoldCosmetic] = all.filter { $0.id != worn?.id }
        let flairs: [GoldCosmetic] = Array(rest.filter { $0.item.kind == .richListFlair }.prefix(2))
        let ground: [GoldCosmetic] = Array(rest.filter { $0.item.kind == .backdrop || $0.item.kind == .screenBackground }.prefix(1))
        let outfit: [GoldCosmetic] = Array(rest.filter { $0.item.kind == .outfit }.prefix(1))
        return flairs + ground + outfit
    }

    private func event(_ set: EventSet) -> some View {
        let all: [GoldCosmetic] = prizes(set)
        let worn: GoldCosmetic? = all.first { $0.item.kind == .outfit }
        let ground: GoldCosmetic? = all.first { $0.item.kind == .backdrop || $0.item.kind == .screenBackground }
        let accent: Color = MB.swatch(set.colors.first ?? 0xFFC93C)
        let deep: Color = MB.swatch(set.colors.count > 1 ? set.colors[1] : 0x0A1220)
        return VStack(spacing: 0) {
            art(worn: worn, orbs: orbs(all, worn: worn), ground: ground, accent: accent, deep: deep)
            details(set, count: all.count)
                .padding(.horizontal, MBStoreTone.side)
                .padding(.bottom, MBStoreTone.side)
        }
        .background(alignment: .top) {
            LinearGradient(colors: [deep, MBStoreTone.navy], startPoint: .center, endPoint: .bottom)
                .frame(height: Self.artHeight + 120)
        }
    }

    private func art(worn: GoldCosmetic?, orbs: [GoldCosmetic], ground: GoldCosmetic?, accent: Color, deep: Color) -> some View {
        ZStack {
            if let ground {
                Color.clear.overlay { BackdropPicture(reward: ground.item, tall: false, moving: false) }.clipped().accessibilityHidden(true)
                LinearGradient(colors: [MBStoreTone.navy.opacity(0.55), deep.opacity(0.35), MBStoreTone.navy], startPoint: .top, endPoint: .bottom)
            }
            MBStoreRays(color: accent, size: 620, strength: 0.5)
            RadialGradient(colors: [accent.opacity(0.55), .clear], center: .center, startRadius: 0, endRadius: 210)
            if let worn {
                StorePrizeArt(reward: worn.item, width: 260, height: 320)
                    .mbGlow(accent.opacity(0.7), radius: 18)
                    .frame(maxHeight: .infinity, alignment: .bottom)
            }
            orbGrid(orbs)
            BoxPicture(kind: chosen, size: 132)
                .mbDrop(0.5, radius: 12, y: 10)
                .frame(maxHeight: .infinity, alignment: .bottom)
                .accessibilityHidden(true)
        }
        .frame(height: Self.artHeight)
        .frame(maxWidth: .infinity)
        .clipped()
    }

    private func orbGrid(_ orbs: [GoldCosmetic]) -> some View {
        VStack {
            HStack { orb(orbs, 0); Spacer(); orb(orbs, 1) }
            Spacer().frame(height: 44)
            HStack { orb(orbs, 2); Spacer(); orb(orbs, 3) }
            Spacer()
        }
        .padding(.horizontal, MB.Space.l)
        .padding(.top, MBStoreTone.side)
    }

    @ViewBuilder private func orb(_ orbs: [GoldCosmetic], _ index: Int) -> some View {
        if orbs.indices.contains(index) {
            let item: GoldCosmetic = orbs[index]
            let tone: Color = MBRarity(item.rarity).vivid
            Button { MBHaptics.play(.tick); prize(item) } label: {
                StorePrizeArt(reward: item.item, width: 76, height: 76)
                    .storeTile(fill: MBStoreTone.shelf, edge: tone, glow: true)
            }
            .buttonStyle(MBPressStyle())
            .accessibilityLabel(item.item.title + ", " + item.rarity.title)
            .accessibilityIdentifier("store-prize-" + item.id)
        } else {
            Color.clear.frame(width: 76, height: 76)
        }
    }

    private func subtitle(_ count: Int) -> String {
        let left: Int = max(0, EventBoxes.nextChangeDay() - EventBoxes.utcDay())
        let time: String = left <= 1 ? "Ends today" : "\(left) days left"
        return "\(count) prizes you can only win here. " + time
    }

    private func details(_ set: EventSet, count: Int) -> some View {
        VStack(spacing: MB.Space.l) {
            VStack(spacing: MB.Space.xs) {
                Text(set.title).storeText(.hero).multilineTextAlignment(.center).accessibilityAddTraits(.isHeader)
                Text(subtitle(count)).storeText(.name, MBStoreTone.soft).multilineTextAlignment(.center)
            }
            .fixedSize(horizontal: false, vertical: true)
            StoreTierPicker(kinds: boxes.map(\.kind), selected: chosen, pick: select, identifier: "store-event-")
            openRow(chosen)
            links(set)
        }
    }

    private func openRow(_ kind: BoxKind) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: MB.Space.l) {
                chances(kind).frame(maxWidth: .infinity, alignment: .leading)
                openButton(kind)
            }
            VStack(spacing: MB.Space.s) {
                chances(kind)
                openButton(kind)
            }
        }
    }

    private func chances(_ kind: BoxKind) -> some View {
        Text(StoreOdds.line(kind))
            .storeText(.note, MBStoreTone.soft)
            .fixedSize(horizontal: false, vertical: true)
            .frame(minWidth: 130, alignment: .leading)
            .accessibilityIdentifier("store-hero-chances")
    }

    private func openButton(_ kind: BoxKind) -> some View {
        let stock: Int = session.state.count(kind)
        let xray: Bool = !paidAllowed
        return Button { MBHaptics.play(.tick); xray ? see(kind) : open(kind) } label: {
            if xray {
                Text("See inside first")
            } else if stock > 0 {
                Text("Open, you have \(stock)")
            } else {
                StoreCoinLabel(lead: "Open for", amount: kind.price)
            }
        }
        .buttonStyle(MBStoreGoldButtonStyle())
        .accessibilityIdentifier("store-hero-open")
    }

    private func links(_ set: EventSet) -> some View {
        VStack(spacing: MB.Space.s) {
            HStack(spacing: MB.Space.s) {
                Button("See every prize") { MBHaptics.play(.tick); see(chosen) }
                    .buttonStyle(MBStoreQuietButtonStyle(wide: true))
                    .accessibilityIdentifier("store-hero-prizes")
                Button("Odds and rules") { MBHaptics.play(.tick); info() }
                    .buttonStyle(MBStoreQuietButtonStyle(wide: true))
                    .accessibilityIdentifier("box-info")
            }
            if let next {
                Text("Next: " + next).storeText(.note, MBStoreTone.faint).accessibilityIdentifier("store-event-next")
            }
        }
    }

    private var quiet: some View {
        ZStack {
            MBStoreRays(color: MBStoreTone.gold, size: 520, strength: 0.3)
            VStack(spacing: MB.Space.l) {
                Text("No event today").storeText(.title).accessibilityAddTraits(.isHeader)
                Text("The everyday boxes are always here.").storeText(.body, MBStoreTone.soft).multilineTextAlignment(.center)
                BoxPicture(kind: quietKind, size: 150)
                StoreTierPicker(kinds: StoreOdds.family(.cabinet), selected: quietKind, pick: select, identifier: "store-quiet-")
                openRow(quietKind)
                Button("See every prize") { MBHaptics.play(.tick); see(quietKind) }
                    .buttonStyle(MBStoreQuietButtonStyle(wide: true))
                    .accessibilityIdentifier("store-hero-prizes")
            }
            .padding(MBStoreTone.side)
        }
        .frame(maxWidth: .infinity)
        .clipped()
    }

    private var quietKind: BoxKind { StoreOdds.family(.cabinet).contains(selected) ? selected : .elite }
}

struct StoreReadyBoxes: View {
    var stock: [BoxKind]
    var openAll: () -> Void
    var see: (BoxKind) -> Void
    private let session = StoreSession.shared

    private var total: Int { stock.reduce(0) { (sum: Int, kind: BoxKind) -> Int in sum + session.state.count(kind) } }

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: MB.Space.s) { title; Spacer(minLength: MB.Space.s); openAllButton }
                VStack(alignment: .leading, spacing: MB.Space.s) { title; openAllButton }
            }
            ScrollView(.horizontal) {
                HStack(spacing: MB.Space.s) {
                    ForEach(stock, id: \.self) { (kind: BoxKind) in chip(kind) }
                }
            }
            .scrollIndicators(.hidden)
        }
        .padding(MB.Space.l)
        .storeTile()
    }

    private var title: some View {
        Text(total == 1 ? "1 box ready to open" : "\(total) boxes ready to open")
            .storeText(.name)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var openAllButton: some View {
        Button("Open all") { MBHaptics.play(.tick); openAll() }
            .buttonStyle(MBStoreGoldButtonStyle(height: 44))
            .accessibilityIdentifier("store-open-all")
    }

    private func chip(_ kind: BoxKind) -> some View {
        let count: Int = session.state.count(kind)
        return Button { MBHaptics.play(.tick); see(kind) } label: {
            VStack(spacing: MB.Space.xxs) {
                BoxPicture(kind: kind, size: 52)
                Text("\(count)").storeText(.note).monospacedDigit()
            }
            .frame(minWidth: 64, minHeight: 80)
            .storeTile(fill: MBStoreTone.shelf, radius: MBStoreTone.tileRadius)
        }
        .buttonStyle(MBPressStyle())
        .accessibilityLabel(kind.title + ", \(count) ready")
        .accessibilityIdentifier("store-stock-" + kind.rawValue)
    }
}
