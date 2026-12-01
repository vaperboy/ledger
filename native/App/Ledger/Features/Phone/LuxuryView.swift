import SwiftUI
import GameCore
import Businesses
import Simulation
#if canImport(UIKit)
import UIKit
#endif

struct LuxuryView: View {
    enum Tab: String { case showroom, vault }

    @Environment(GameStore.self) var store
    @State private var tab: Tab = .showroom
    @State private var itemSheet: String? = nil
    @State private var inspected: Int? = nil

    private var P: OutsidePalette { .luxury }

    var body: some View {
        Group {
            if let e = store.engine {
                if e.luxuryGate == .accepted { app(e) } else { LuxuryGateView() }
            }
        }
        .outsideScreen(P)
    }

    private func app(_ e: GameEngine) -> some View {
        VStack(spacing: 0) {
            LuxuryHeader()
            content
        }
        .safeAreaInset(edge: .bottom, spacing: 0) { tabBar }
        .mbSheet(item: Binding(get: { itemSheet.map { LuxuryID(id: $0) } }, set: { itemSheet = $0?.id }), detent: .fit, bleed: true) { (s: LuxuryID) in
            LuxuryItemSheet(itemID: s.id) { itemSheet = nil; tab = .vault }
        }
        .mbSheet(item: Binding(get: { inspected.map { LuxuryPieceID(id: $0) } }, set: { inspected = $0?.id }), detent: .fit, bleed: true) { (s: LuxuryPieceID) in
            LuxuryInspectSheet(pieceID: s.id)
        }
    }

    private var content: some View {
        SegmentPager(items: [Tab.showroom, Tab.vault], selection: $tab) { (t: Tab) in
            switch t {
            case .showroom: LuxuryShowroom { itemSheet = $0 }
            case .vault: LuxuryVaultTab(onInspect: { inspected = $0 }, onShowroom: { tab = .showroom })
            }
        }
    }

    private var tabBar: some View {
        HStack(spacing: 0) {
            tabButton(.showroom, "Showroom", Glyph.luxury)
            tabButton(.vault, "My Vault", Glyph.bank)
        }
        .padding(.top, Theme.Space.xs)
        .background(P.page.ignoresSafeArea(edges: .bottom))
        .overlay(alignment: .top) { Hairline() }
    }

    private func tabButton(_ t: Tab, _ name: String, _ glyph: String) -> some View {
        let on: Bool = tab == t
        return Button { MBHaptics.play(.select); tab = t } label: {
            VStack(spacing: Theme.Space.xxs) {
                LedgerGlyph(glyph: glyph, size: Theme.Icon.medium, tint: on ? P.accent : P.inkFaint)
                Text(name).textStyle(.caption, tint: on ? P.accent : P.inkFaint, weight: on ? .semibold : .regular)
            }
            .frame(maxWidth: .infinity, minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle())
        .accessibilityIdentifier("luxury-tab-" + t.rawValue)
        .accessibilityLabel(name)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

struct LuxuryID: Identifiable { let id: String }
struct LuxuryPieceID: Identifiable { let id: Int }

struct LuxuryHeader: View {
    @Environment(GameStore.self) var store
    private var P: OutsidePalette { .luxury }

    var body: some View {
        if let e = store.engine {
            VStack(spacing: Theme.Space.xxs) {
                ZStack {
                    HStack { OutsideBack(); Spacer(minLength: 0) }
                    Text("PRIVATE SALES").font(.system(size: 15, weight: .medium, design: .serif)).tracking(4).foregroundStyle(P.ink)
                        .accessibilityAddTraits(.isHeader)
                }
                Text("Cash available " + store.short(max(0, e.state.cash))).textStyle(.caption, tint: P.inkFaint, numeric: true)
            }
            .padding(.horizontal, Theme.Space.s)
            .padding(.top, Theme.Space.xs).padding(.bottom, Theme.Space.s)
            .overlay(alignment: .bottom) { Hairline() }
        }
    }
}

struct LuxuryPhoto: View {
    var itemID: String
    var height: CGFloat
    private var P: OutsidePalette { .luxury }

    var body: some View {
        Color.clear
            .frame(maxWidth: .infinity).frame(height: height)
            .overlay { picture }
            .background(P.cardDeep)
            .clipped()
    }

    @ViewBuilder private var picture: some View {
        ArtLoaded(source: ArtLibrary.luxurySource(itemID: itemID), size: CGSize(width: 430, height: 430)) { phase in
            switch phase {
            case .image(let img): img.resizable().scaledToFill()
            case .loading: Color.clear.overlay { ArtPlaceholder(shape: .rounded(0.22)) }
            case .missing: ThumbnailView(kind: .luxury, key: itemID, size: 72, shape: .square)
            }
        }
    }
}

enum LuxuryFacts {
    static func item(_ id: String) -> Luxury.Item? { Luxury.item(id) }
    static func categoryName(_ it: Luxury.Item) -> String { Luxury.categories.first { $0.id == it.category }?.name ?? it.category }
    static func percent(_ v: Double) -> String {
        let n: Double = (v * 1000).rounded() / 10
        return (n > 0 ? "+" : "") + String(format: "%.1f%%", n)
    }
}
