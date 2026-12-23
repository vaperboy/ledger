import SwiftUI
import GameCore
import Businesses
import Simulation
import Countries

struct LuxuryView: View {
    enum Tab: String, Hashable { case showroom, vault }

    @Environment(GameStore.self) var store
    @DayKept("luxury") private var tab: Tab = .showroom
    @State private var itemSheet: LuxuryID? = nil
    @State private var inspected: LuxuryPieceID? = nil
    @State private var bought = false
    @State private var passedCover = false
    @State private var headerHeight: CGFloat = MB.Space.touch * 2

    var body: some View {
        GeometryReader { (geo: GeometryProxy) in
            let top: CGFloat = geo.safeAreaInsets.top
            ZStack(alignment: .top) {
                if store.engine != nil {
                    pages(top: top + headerHeight)
                        .ignoresSafeArea(edges: .top)
                }
                header
                    .onGeometryChange(for: CGFloat.self, of: { (g: GeometryProxy) -> CGFloat in g.size.height }) { (h: CGFloat) in
                        if abs(h - headerHeight) > 0.5 { headerHeight = h }
                    }
            }
        }
        .mbAppPage()
        .mbSheet(item: $itemSheet, detent: .full, bleed: true) { (s: LuxuryID) in
            LuxuryItemSheet(itemID: s.id, onBought: { bought = true })
        }
        .mbSheet(item: $inspected, detent: .full, bleed: true) { (s: LuxuryPieceID) in
            LuxuryInspectSheet(pieceID: s.id)
        }
        .onChange(of: MBReceiptCenter.shared.current) { _, new in
            guard bought else { return }
            if new != nil {
                itemSheet = nil
            } else {
                bought = false
                show(.vault)
            }
        }
    }

    private var header: some View {
        LuxuryHeader(title: tab == .showroom ? "MAISON" : "VAULT", solid: tab == .vault || passedCover) {
            if tab == .showroom {
                Button { show(.vault) } label: { switchLabel("Vault") }
                    .buttonStyle(MBPressStyle())
                    .accessibilityIdentifier("luxury-tab-vault")
                    .mbReceiptTarget("luxury-tab-vault")
            } else {
                Button { show(.showroom) } label: { switchLabel("Showroom") }
                    .buttonStyle(MBPressStyle())
                    .accessibilityIdentifier("luxury-tab-showroom")
            }
        }
    }

    private func switchLabel(_ text: String) -> some View {
        Text(text).mbText(.body, color: MB.ink)
            .mbOneLine()
            .frame(minWidth: MB.Space.touch, minHeight: MB.Space.touch)
            .contentShape(Rectangle())
    }

    private func show(_ next: Tab) {
        MBSound.play(.select)
        withAnimation(MBMotion.tabContent) { tab = next }
    }

    private func pages(top: CGFloat) -> some View {
        MBPager(items: [Tab.showroom, Tab.vault], selection: $tab) { (t: Tab) in
            switch t {
            case .showroom:
                LuxuryShowroom(top: top, onPassed: { (v: Bool) in passedCover = v }, onOpen: { (id: String) in itemSheet = LuxuryID(id: id) })
            case .vault:
                LuxuryVaultTab(top: top, onInspect: { (id: Int) in inspected = LuxuryPieceID(id: id) }, onShowroom: { show(.showroom) })
            }
        }
    }
}

struct LuxuryID: Identifiable { let id: String }
struct LuxuryPieceID: Identifiable { let id: Int }

struct LuxuryHeader<Switch: View>: View {
    let title: String
    let solid: Bool
    @ViewBuilder var switcher: () -> Switch
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.mbPalette) private var palette

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                Text(title)
                    .font(MBFont.custom(size: 24, weight: 500, figure: false, relativeTo: .title2, type: type, family: .bodoni))
                    .tracking(MB.Space.snug)
                    .lineLimit(1)
                    .minimumScaleFactor(0.4)
                    .foregroundStyle(palette.look.ink)
                    .padding(.horizontal, MB.Space.touch * 2)
                    .accessibilityLabel(title == "MAISON" ? "Luxury" : "My vault")
                    .accessibilityAddTraits(.isHeader)
                HStack(spacing: MB.Space.s) {
                    MBAppBack()
                    Spacer(minLength: 0)
                    switcher()
                }
            }
            HStack(spacing: 0) {
                Spacer(minLength: 0)
                MBAppTools(place: "Luxury")
            }
        }
        .padding(.horizontal, MB.Space.l)
        .frame(maxWidth: .infinity)
        .background {
            palette.look.ground
                .opacity(solid ? 1 : 0)
                .ignoresSafeArea(edges: .top)
                .animation(MBMotion.fade, value: solid)
                .allowsHitTesting(solid)
        }
    }
}

enum LuxuryFacts {
    static func categoryName(_ it: Luxury.Item) -> String { Luxury.categories.first { $0.id == it.category }?.name ?? it.category }
    static func percent(_ v: Double) -> String {
        let n: Double = (v * 1000).rounded() / 10
        return Figures.percentChange(n / 100, decimals: 1)
    }
}

struct LuxuryPicture: View {
    var source: ArtSource?
    var fit = false

    var body: some View {
        GeometryReader { g in
            ArtImage(source: source, size: g.size, contentMode: fit ? .fit : .fill, shape: .rounded(0.1)) {
                MBIconView(.diamond, size: 28, color: MB.inkFaint).frame(width: g.size.width, height: g.size.height)
            }
        }
    }
}
