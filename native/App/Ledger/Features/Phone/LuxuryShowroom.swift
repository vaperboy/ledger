import SwiftUI
import GameCore
import Businesses
import Countries
import Simulation

struct LuxuryShowroomSummary: ScreenSummary {
    struct Page: Equatable, Sendable, Identifiable {
        let id: String
        let name: String
        let category: String
        let trend: String
        let percent: String
        let growth: Double
        let price: Double
        let upkeep: Double
        let owned: Bool
        let photo: ArtSource?
    }

    let pages: [Page]

    static func make(_ e: GameEngine, category: String, highFirst: Bool) -> LuxuryShowroomSummary {
        let owned: Set<String> = Set(e.luxuryPieces.map { $0.item.id })
        let all: [(Luxury.Item, String)] = Luxury.categories
            .filter { category == "all" || $0.id == category }
            .flatMap { c in c.items.map { ($0, c.name) } }
        let sorted: [(Luxury.Item, String)] = all.sorted { highFirst ? $0.0.price > $1.0.price : $0.0.price < $1.0.price }
        let pages: [Page] = sorted.map { (it: Luxury.Item, name: String) in
            Page(id: it.id, name: it.name, category: name, trend: it.trend, percent: LuxuryFacts.percent(it.growth), growth: it.growth,
                 price: it.price, upkeep: it.monthlyUpkeep, owned: owned.contains(it.id), photo: ArtLibrary.luxurySource(itemID: it.id))
        }
        return LuxuryShowroomSummary(pages: pages)
    }
}

struct LuxuryShowroom: View {
    @Environment(GameStore.self) var store
    var onOpen: (String) -> Void
    @State private var category = "all"
    @State private var highFirst = true
    @State private var current: String? = nil
    @State private var settles = 0

    private var key: String { category + (highFirst ? "-high" : "-low") }

    var body: some View {
        if let s = store.summary("luxury.showroom." + key, { (e: GameEngine) -> LuxuryShowroomSummary in
            LuxuryShowroomSummary.make(e, category: category, highFirst: highFirst)
        }), let e = store.engine {
            VStack(spacing: MB.Space.s) {
                MBSegmented(selection: $category, items: ["all"] + Luxury.categories.map { $0.id },
                            title: { (id: String) -> String in id == "all" ? "All" : (Luxury.categories.first { $0.id == id }?.name ?? id) },
                            style: .tabs, label: "Category")
                    .padding(.horizontal, MB.Space.page)
                HStack {
                    Text(s.pages.count == 1 ? "1 piece" : "\(s.pages.count) pieces").mbText(.overline, color: PhoneApp.luxury.mbAccent.color)
                    Spacer(minLength: 0)
                    Button(highFirst ? "Highest price first" : "Lowest price first") { MBHaptics.play(.select); highFirst.toggle() }
                        .buttonStyle(MBQuietButtonStyle())
                        .accessibilityIdentifier("luxury-sort")
                }
                .padding(.horizontal, MB.Space.page)
                pager(s, e)
                    .spotlightReserve()
                    .id(key)
                    .transition(.opacity)
            }
            .animation(MBMotion.fade, value: key)
            .onChange(of: key) { _, _ in current = s.pages.first?.id }
        }
    }

    private func pager(_ s: LuxuryShowroomSummary, _ e: GameEngine) -> some View {
        let lead: String? = current ?? s.pages.first?.id
        return ScrollView(.vertical) {
            LazyVStack(spacing: 0) {
                ForEach(Array(s.pages.enumerated()), id: \.element.id) { (n: Int, p: LuxuryShowroomSummary.Page) in
                    LuxuryPage(page: p, first: n == 0, lit: lead == p.id, settles: settles, currency: e.homeCurrency, onOpen: { onOpen(p.id) })
                        .containerRelativeFrame(.vertical)
                        .id(p.id)
                }
            }
            .scrollTargetLayout()
        }
        .scrollIndicators(.hidden)
        .scrollTargetBehavior(.paging)
        .scrollPosition(id: $current)
        .onScrollPhaseChange { _, new in
            if new == .idle { settles += 1 }
        }
    }
}

struct LuxuryPage: View {
    @Environment(\.mbMotion) private var motion
    @Environment(\.mbAmbient) private var ambient
    var page: LuxuryShowroomSummary.Page
    var first: Bool
    var lit: Bool
    var settles: Int
    var currency: Currency
    var onOpen: () -> Void
    @State private var sheen: CGFloat = -0.4

    private struct SheenKey: Equatable { let lit: Bool; let settles: Int; let running: Bool }

    var body: some View {
        Button(action: { MBHaptics.play(.tick); onOpen() }) {
            GeometryReader { g in
                VStack(spacing: MB.Space.m) {
                    picture
                        .frame(height: max(140, g.size.height * 0.62))
                    plate
                        .padding(.horizontal, MB.Space.m)
                    Spacer(minLength: 0)
                }
                .padding(.bottom, MB.Space.m)
                .frame(width: g.size.width, height: g.size.height, alignment: .top)
                .mbCard()
            }
            .padding(.vertical, MB.Space.xl / 2)
            .padding(.horizontal, MB.Space.page)
        }
        .buttonStyle(MBPressStyle())
        .accessibilityIdentifier(first ? "luxury-hero" : "luxury-piece-" + page.id)
        .accessibilityLabel(page.name + (page.owned ? ", in your vault" : ""))
        .task(id: SheenKey(lit: lit, settles: settles, running: ambient.isRunning)) { await runSheen() }
    }

    private var picture: some View {
        let still: Bool = motion.reduceMotion
        return LuxuryPicture(source: page.photo)
            .clipShape(UnevenRoundedRectangle(topLeadingRadius: MB.Radius.card, topTrailingRadius: MB.Radius.card, style: .continuous))
            .overlay(alignment: .topTrailing) {
                if page.owned { MBStatusPill(text: "In your vault", state: .ok, overPicture: true).padding(MB.Space.s) }
            }
            .scrollTransition(.interactive, axis: .vertical) { content, phase in
                content.offset(y: still ? 0 : phase.value * -24).scaleEffect(still ? 1 : 1 + abs(phase.value) * 0.04)
            }
    }

    private var plate: some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            HStack(spacing: MB.Space.xs) {
                MBIconView(.diamond, size: 12, color: MB.brassHi)
                Text(page.category).mbText(.overline, color: MB.brassHi)
            }
            Text(page.name).mbText(.screenTitle, color: MB.inkBright).fixedSize(horizontal: false, vertical: true)
            MBMoney(amount: page.price, currency: currency, role: .cardFigure, kind: .cost).foregroundStyle(MB.inkBright)
            Text(currency.short(page.upkeep) + " a month to keep").mbText(.caption, color: MB.ink)
            HStack(spacing: MB.Space.s) {
                Text(page.trend).mbText(.caption, color: MB.ink)
                MBPill(text: page.percent, direction: page.growth >= 0 ? .up : .down)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbFeatureCard(sheenPhase: sheen)
    }

    private func runSheen() async {
        sheen = -0.4
        guard lit, ambient.isRunning else { return }
        while !Task.isCancelled {
            withAnimation(MBMotion.timed(.linear, 1.2 / MBMotion.speed)) { sheen = 1.4 }
            await MBMotion.sleep(1.2)
            sheen = -0.4
            await MBMotion.sleep(4.8)
        }
    }
}
