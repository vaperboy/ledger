import SwiftUI
import GameCore
import Businesses
import Simulation
import Countries

struct LuxuryView: View {
    enum Tab: Hashable { case showroom, vault }

    @Environment(GameStore.self) var store
    @State private var tab: Tab = .showroom
    @State private var itemSheet: LuxuryID? = nil
    @State private var inspected: LuxuryPieceID? = nil
    @State private var gateSeen = false
    @State private var passed = false
    @State private var bought = false

    private var accent: MBAccent { PhoneApp.luxury.mbAccent }

    private var showApp: Bool {
        guard let e = store.engine, e.luxuryGate == .accepted else { return false }
        return passed || !gateSeen
    }

    var body: some View {
        ZStack {
            if let e = store.engine {
                if showApp {
                    app(e).transition(.mbCard)
                } else {
                    LuxuryGateView(onOpened: { withAnimation(MBMotion.enter) { passed = true } })
                        .onAppear { gateSeen = true }
                }
            }
        }
        .mbScreen(title: "Private sales", accent: accent) {
            if showApp, let e = store.engine {
                MBCashPill(label: "Cash", amount: max(0, e.state.cash), currencyCode: e.homeCurrencyCode, spokenOwner: "you")
            }
        }
        .mbSheet(item: $itemSheet, detent: .full) { (s: LuxuryID) in
            LuxuryItemSheet(itemID: s.id, onBought: { bought = true })
        }
        .mbSheet(item: $inspected, detent: .full) { (s: LuxuryPieceID) in
            LuxuryInspectSheet(pieceID: s.id)
        }
        .onChange(of: MBReceiptCenter.shared.current) { _, new in
            guard bought else { return }
            if new != nil {
                itemSheet = nil
            } else {
                bought = false
                withAnimation(MBMotion.tabContent) { tab = .vault }
            }
        }
    }

    private func app(_ e: GameEngine) -> some View {
        VStack(spacing: MB.Space.m) {
            MBSegmented(selection: $tab, items: [Tab.showroom, Tab.vault], title: { (t: Tab) -> String in t == .showroom ? "Showroom" : "My vault" },
                        style: .tabs, label: "Private sales")
                .accessibilityIdentifier("luxury-tabs")
                .mbReceiptTarget("luxury-tab-vault")
                .padding(.horizontal, MB.Space.page)
            Group {
                switch tab {
                case .showroom: LuxuryShowroom { itemSheet = LuxuryID(id: $0) }
                case .vault: LuxuryVaultTab(onInspect: { inspected = LuxuryPieceID(id: $0) }, onShowroom: { withAnimation(MBMotion.tabContent) { tab = .showroom } })
                }
            }
            .transition(.opacity)
            .animation(MBMotion.tabContent, value: tab)
        }
    }
}

struct LuxuryID: Identifiable { let id: String }
struct LuxuryPieceID: Identifiable { let id: Int }

enum LuxuryFacts {
    static func categoryName(_ it: Luxury.Item) -> String { Luxury.categories.first { $0.id == it.category }?.name ?? it.category }
    static func percent(_ v: Double) -> String {
        let n: Double = (v * 1000).rounded() / 10
        return NumberStyle.home.percentPoints(n, decimals: 1, signed: true)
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
