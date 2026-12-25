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
    var stock: [BoxKind] = []
    var rewards = 0
    var deals = 0
    var collect: () -> Void = {}
    var seeDeals: () -> Void = {}

    static let artHeight: CGFloat = 232
    static let personWidth: CGFloat = 150
    static let chestSize: CGFloat = 112
    private static let bleed: CGFloat = 180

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
                hall(running)
                eventPill(running)
            } else {
                chests
            }
            headline
        }
        .padding(.horizontal, MB.Space.page)
        .frame(maxWidth: .infinity)
    }

    private func hall(_ set: EventSet) -> some View {
        let accent: Color = MB.swatch(set.colors.first ?? 0xFFC93C)
        let deep: Color = MB.swatch(set.colors.count > 1 ? set.colors[1] : 0x0A1220)
        return HStack(alignment: .bottom, spacing: MB.Space.xs) {
            person
            BoxPicture(kind: chosen, size: Self.chestSize)
                .mbDrop(0.5, radius: 12, y: 10)
                .accessibilityHidden(true)
        }
        .frame(height: Self.artHeight, alignment: .bottom)
        .frame(maxWidth: .infinity)
        .background(alignment: .top) { scenery(accent: accent, deep: deep) }
    }

    private func scenery(accent: Color, deep: Color) -> some View {
        Color.clear
            .frame(height: Self.artHeight + Self.bleed)
            .overlay {
                ZStack {
                    LinearGradient(colors: [deep, MBStoreTone.navy], startPoint: .top, endPoint: .bottom)
                    MBStoreRays(color: accent, size: 620, strength: 0.5)
                    RadialGradient(colors: [accent.opacity(0.55), .clear], center: .center, startRadius: 0, endRadius: 210)
                }
            }
            .padding(.horizontal, -MB.Space.page)
            .clipped()
            .offset(y: -Self.bleed)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    private var person: some View {
        HalfBodyAvatar(look: local.avatar, width: Self.personWidth)
            .mbGlow(MBStoreTone.ink.opacity(0.35), radius: 18)
            .accessibilityHidden(true)
            .accessibilityIdentifier("store-hero-person")
    }

    private func eventPill(_ set: EventSet) -> some View {
        let left: Int = max(0, EventBoxes.nextChangeDay() - EventBoxes.utcDay())
        let time: String = left <= 1 ? "less than \(RealTimeWords.days(1)) left" : RealTimeWords.daysLeft(left)
        return Button { MBHaptics.play(.tick); see(chosen) } label: {
            HStack(spacing: MB.Space.xs) {
                MBIconView(.clock, size: 14, color: MBStoreTone.urgent)
                Text(set.title + ", " + time).storeText(.name).lineLimit(2).multilineTextAlignment(.center)
                MBIconView(.chevron, size: 12, color: MBStoreTone.faint)
            }
            .padding(.horizontal, MB.Space.m)
            .frame(minHeight: MB.Space.touch)
            .background(Capsule().fill(MBStoreTone.raised))
        }
        .buttonStyle(MBPressStyle())
        .accessibilityIdentifier("store-event-row")
    }

    private var chests: some View {
        let kinds: [BoxKind] = StoreOdds.family(.cabinet)
        let layout: AnyLayout = type.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: MB.Space.s)) : AnyLayout(HStackLayout(alignment: .bottom, spacing: MB.Space.s))
        return VStack(spacing: MB.Space.s) {
            person.frame(height: 150, alignment: .top).clipped()
            layout {
                ForEach(kinds, id: \.self) { (kind: BoxKind) in chest(kind) }
            }
        }
        .background { MBStoreRays(color: MBStoreTone.gold, size: 520, strength: 0.3) }
    }

    private func chest(_ kind: BoxKind) -> some View {
        let on: Bool = kind == quietKind
        let held: Int = session.state.count(kind)
        return Button { MBHaptics.play(.select); select(kind) } label: {
            VStack(spacing: MB.Space.xxs) {
                BoxPicture(kind: kind, size: 72)
                Text(StoreOdds.tierTitle(kind)).storeText(.name)
                Text(held > 0 ? (held == 1 ? "1 is yours" : "\(held) are yours") : StoreText.gold(kind.price))
                    .storeText(.note, MBStoreTone.gold)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .padding(MB.Space.xs)
            .frame(maxWidth: .infinity)
            .storeTile(fill: on ? MBStoreTone.gold.opacity(0.16) : MBStoreTone.raised, edge: on ? MBStoreTone.gold : nil, radius: MBStoreTone.tileRadius)
        }
        .buttonStyle(MBPressStyle())
        .accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityIdentifier("store-quiet-" + kind.rawValue)
    }

    @ViewBuilder private var headline: some View {
        if waiting > 0 {
            StoreHeadline(title: waiting == 1 ? "1 box is waiting for you" : "\(waiting) boxes are waiting for you",
                          line: running == nil ? "Or tap one to see its chances and prizes." : "")
            button(waiting == 1 ? "Open 1 box" : "Open \(waiting) boxes", identifier: "store-open-all", action: openAll)
        } else if rewards > 0 {
            StoreHeadline(title: rewards == 1 ? "A reward is ready for you" : "\(rewards) rewards are ready for you")
            button(rewards == 1 ? "Collect it" : "Collect them", identifier: "store-open-pass", action: collect)
        } else if let running {
            StoreHeadline(title: running.title, line: "\(running.items.count) prizes only won here")
            openButton(chosen)
        } else {
            StoreHeadline(title: deals == 0 ? "No event today" : deals == 1 ? "1 look costs less today" : "\(deals) looks cost less today",
                          line: "These boxes are always here.")
            if deals > 0 { button("See them", identifier: "store-see-deals", action: seeDeals) }
        }
        if running == nil {
            Button("See every prize") { MBHaptics.play(.tick); see(quietKind) }
                .buttonStyle(MBStoreQuietButtonStyle(height: MB.Space.touch))
                .accessibilityIdentifier("store-hero-prizes")
            StoreChanceBar(kind: quietKind).accessibilityIdentifier("store-hero-chances")
            if waiting == 0 && deals == 0 && rewards == 0 { openButton(quietKind) }
        }
    }

    private func button(_ title: String, identifier: String, action: @escaping () -> Void) -> some View {
        Button(title) { MBHaptics.play(.tick); action() }
            .buttonStyle(MBStoreGoldButtonStyle(wide: true))
            .accessibilityIdentifier(identifier)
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
        .buttonStyle(MBStoreGoldButtonStyle(wide: true))
        .accessibilityIdentifier("store-hero-open")
    }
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
