import SwiftUI
import Simulation

enum StoreAisle: String, CaseIterable, Identifiable {
    case cards, backdrops, gold, season, outfits, boxes, plans

    var id: String { rawValue }
    var title: String { rawValue.capitalized }

    var row: StoreRow {
        switch self {
        case .cards: return .looks
        case .outfits: return .outfits
        case .backdrops: return .backdrops
        case .boxes: return .boxes
        case .gold: return .gold
        case .season: return .pass
        case .plans: return .plans
        }
    }

    static func shown(hasSeason: Bool) -> [StoreAisle] { allCases.filter { (a: StoreAisle) -> Bool in a != .season || hasSeason } }
}

struct StoreAisleBar: View {
    var aisles: [StoreAisle]
    var pick: (StoreRow) -> Void

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: MB.Space.xs) {
                ForEach(aisles) { (aisle: StoreAisle) in chip(aisle) }
            }
            .padding(.horizontal, MB.Space.page)
        }
        .scrollIndicators(.hidden)
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }

    private func chip(_ aisle: StoreAisle) -> some View {
        Button { MBHaptics.play(.select); pick(aisle.row) } label: {
            Text(aisle.title)
                .storeText(.note)
                .lineLimit(1)
                .fixedSize()
                .padding(.horizontal, MB.Space.m)
                .frame(minHeight: 30)
                .background(Capsule().fill(MBStoreTone.navy.opacity(0.72)))
                .overlay(Capsule().strokeBorder(MBStoreTone.ink.opacity(0.22), lineWidth: 1))
                .frame(minHeight: MB.Space.touch)
                .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
        .accessibilityIdentifier("store-aisle-" + aisle.rawValue)
    }
}

private struct StoreScenery: View {
    var top: Color
    var ray: Color
    @Environment(\.ledgerReduceMotion) private var reduceMotion

    var body: some View {
        ZStack(alignment: .top) {
            LinearGradient(stops: [.init(color: MBStoreTone.navy, location: 0), .init(color: top, location: 0.08),
                                   .init(color: top.opacity(0.55), location: 0.55), .init(color: MBStoreTone.navy, location: 1)],
                           startPoint: .top, endPoint: .bottom)
            MBStoreRays(color: ray, size: 540, strength: 0.28)
                .offset(y: 150)
                .visualEffect { [still = reduceMotion] (content, proxy) in
                    content.offset(y: still ? 0 : proxy.frame(in: .scrollView).minY * -0.18)
                }
        }
        .background(MBStoreTone.navy)
        .clipped()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

struct StoreOddsLines: View {
    var kind: BoxKind

    var body: some View {
        VStack(spacing: 0) {
            ForEach(StoreOdds.shares(kind), id: \.rarity) { (share: (rarity: BoxRarity, percent: Double)) in
                Text(share.rarity.title + " " + StoreOdds.percentText(share.percent))
                    .storeText(.note, MBStoreTone.soft)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
        }
        .accessibilityHidden(true)
    }
}

extension View {
    @ViewBuilder func storeScene(top: Color, ray: Color, empty: Bool = false) -> some View {
        if empty {
            frame(maxWidth: .infinity)
        } else {
            padding(.horizontal, MB.Space.page)
                .padding(.vertical, MB.Space.page)
                .frame(maxWidth: .infinity)
                .background { StoreScenery(top: top, ray: ray) }
        }
    }
}
