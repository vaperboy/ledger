import SwiftUI
import Simulation

struct BoxFan: View {
    var entries: [HaulEntry]
    var flipped: Int
    var bestLifted: Bool
    var pick: Binding<String?>
    var onBestFace: (() -> Void)? = nil
    var onFace: ((Int) -> Void)? = nil

    @State private var dealt: Int = 0
    @AccessibilityFocusState private var focus: Int?
    @Environment(\.ledgerReduceMotion) private var reduceMotion

    private let radius: Double = 300

    var body: some View {
        GeometryReader { (g: GeometryProxy) in
            let width: CGFloat = g.size.width < 375 ? 56 : 64
            ZStack {
                ForEach(Array(entries.enumerated()), id: \.offset) { (i: Int, e: HaulEntry) in
                    card(i, e, width: width)
                }
            }
            .frame(width: g.size.width, height: g.size.height)
        }
        .accessibilityElement(children: .contain)
        .task { await deal() }
        .onChange(of: flipped) { _, now in
            if now >= entries.count && !entries.isEmpty { focus = entries.count - 1 }
        }
    }

    @ViewBuilder private func card(_ i: Int, _ e: HaulEntry, width: CGFloat) -> some View {
        let theta: Double = (Double(i) - Double(entries.count - 1) / 2) * 6
        let rad: Double = theta * Double.pi / 180
        let best: Bool = i == entries.count - 1
        let lifted: Bool = best && bestLifted
        let placed: Bool = i < dealt
        let picked: Bool = pick.wrappedValue == e.id
        let slot: CGSize = CGSize(width: radius * sin(rad), height: radius * (1 - cos(rad)))
        let tone: MBRarity = MBRarity(e.rarity)
        let revealed: Bool = i < flipped
        LootFlipCard(entry: e, faceUp: i < flipped, width: width, duration: best ? LootTiming.flipFull : LootTiming.fanFlip,
                     onFace: { if best { onBestFace?() } else { onFace?(i) } })
            .overlay {
                if picked {
                    RoundedRectangle(cornerRadius: width * 0.14, style: .continuous).strokeBorder(MB.brassHi, lineWidth: 1.5)
                } else if revealed, tone > .common {
                    RoundedRectangle(cornerRadius: width * 0.14, style: .continuous).strokeBorder(tone.vivid, lineWidth: 1)
                }
            }
            .background {
                if revealed, !reduceMotion, tone > .common {
                    LootFlash(color: tone.vivid).scaleEffect(0.4)
                }
            }
            .rotationEffect(.degrees(theta), anchor: .bottom)
            .scaleEffect(lifted ? 1.12 : placed ? 1 : 0.4)
            .offset(x: placed ? slot.width : 0, y: (placed ? slot.height : 0) + (lifted ? -24 : 0) + (picked ? -12 : 0))
            .opacity(placed ? 1 : 0)
            .zIndex(lifted ? 1 : Double(i) / 100)
            .animation(MBMotion.enter, value: placed)
            .animation(MBMotion.enter, value: lifted)
            .animation(MBMotion.enter, value: picked)
            .onTapGesture {
                guard flipped >= entries.count else { return }
                MBHaptics.play(.tick)
                pick.wrappedValue = e.id
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(i < flipped ? e.title + ", " + e.line : "Card \(i + 1) of \(entries.count), face down")
            .accessibilityAddTraits(.isButton)
            .accessibilityFocused($focus, equals: i)
    }

    private func deal() async {
        if reduceMotion {
            dealt = entries.count
            return
        }
        for i in 0..<entries.count {
            dealt = i + 1
            try? await Task.sleep(nanoseconds: UInt64(LootTiming.fanDeal * 1_000_000_000))
        }
    }
}

struct BoxHaulPanel: View {
    var entry: HaulEntry?
    var summary: String
    var all: [HaulEntry]
    var pieces: [ArtifactItem]
    var desk: PieceDesk
    private let session = StoreSession.shared

    var body: some View {
        VStack(spacing: MB.Space.s) {
            if let entry { panel(entry) }
            Text(summary).mbText(.caption, color: MB.inkSoft).multilineTextAlignment(.center)
            if !all.isEmpty {
                VStack(spacing: 0) {
                    ForEach(all) { (e: HaulEntry) in
                        MBRow(title: e.count > 1 ? "\(e.count)x " + e.title : e.title, subtitle: e.kind == .gold ? "+" + e.goldTotal.formatted() : e.detail) {
                            RewardThumb(item: e.unlockable, size: 34, opensPreview: false)
                        } trailing: {
                            MBPill(text: MBRarity(e.rarity).title, tint: (fill: MBRarity(e.rarity).vivid, ink: MBRarity(e.rarity).ink))
                        }
                    }
                }
            }
            duplicatesRow
        }
    }

    private func panel(_ e: HaulEntry) -> some View {
        VStack(spacing: MB.Space.s) {
            HStack(spacing: MB.Space.s) {
                RewardThumb(item: e.unlockable, size: 52)
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(e.title).mbText(.name).lineLimit(1).minimumScaleFactor(0.8)
                    Text(e.unlockable.kindLine).mbText(.caption, color: MB.inkSoft).lineLimit(1)
                    Text(note(e)).mbText(.caption, color: MBRarity(e.rarity).vivid).lineLimit(2).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            if fate(e) == nil { RewardUseBar(item: e.unlockable, showsPlace: e.kind == .artifact).id(e.id) }
            if let item = e.item { PieceActions(item: item, desk: desk) }
        }
        .frame(maxWidth: 320)
    }

    private func fate(_ e: HaulEntry) -> PieceFate? {
        guard let item = e.item else { return nil }
        return desk.fates[item.id]
    }

    private func note(_ e: HaulEntry) -> String {
        switch e.kind {
        case .artifact:
            guard let item = e.item else { return e.line }
            return e.rarity.title + ", " + ArtifactCatalog.label(item) + ". Market " + session.money(AuctionMarket.suggestedStart(e.rarity, priceLevel: session.priceLevel))
        case .cosmetic: return e.rarity.title + ". In your wardrobe."
        case .gold: return "Added to your gold."
        case .cash: return "Paid into your personal account."
        }
    }

    @ViewBuilder private var duplicatesRow: some View {
        let dupes: [ArtifactItem] = desk.open(session.state.cabinet.duplicates(among: pieces))
        if !dupes.isEmpty && session.canSellForCash {
            let total: Int = dupes.reduce(0) { $0 + session.quickPrice($1) }
            Button { Task { await desk.sell(dupes) } } label: {
                Text("Sell all duplicates (\(dupes.count)) for \(session.money(total))").lineLimit(1).minimumScaleFactor(0.7)
            }
            .buttonStyle(MBSecondaryButtonStyle(size: .small))
            .disabled(desk.busy)
            .accessibilityIdentifier("sell-duplicates")
        }
    }
}
