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
    let open: Bool
    let threshold: Double
    let netWorth: Double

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
        return LuxuryShowroomSummary(pages: pages, open: e.luxuryOpen, threshold: e.luxuryGateThreshold, netWorth: e.netWorth.total)
    }
}

struct LuxuryShowroom: View {
    @Environment(GameStore.self) var store
    @Environment(\.dynamicTypeSize) private var type
    var onOpen: (String) -> Void
    @State private var category = "all"
    @State private var highFirst = true

    private var key: String { category + (highFirst ? "-high" : "-low") }

    var body: some View {
        if let s = store.summary("luxury.showroom." + key, { (e: GameEngine) -> LuxuryShowroomSummary in
            LuxuryShowroomSummary.make(e, category: category, highFirst: highFirst)
        }), let e = store.engine {
            MBScroll {
                if !s.open { openingRow(s, e.homeCurrency) }
                if let first = s.pages.first { plate(first, at: 0, height: 320, e.homeCurrency) }
                categoryChips
                HStack {
                    Text(s.pages.count == 1 ? "1 piece" : "\(s.pages.count) pieces").mbText(.cardTitle)
                    Spacer(minLength: MB.Space.s)
                    Button(highFirst ? "Highest price first" : "Lowest price first") { MBHaptics.play(.select); highFirst.toggle() }
                        .buttonStyle(MBQuietButtonStyle())
                        .accessibilityIdentifier("luxury-sort")
                }
                ForEach(LuxuryShelf.rows(count: s.pages.count, wides: true)) { (row: LuxuryShelf.Row) in
                    if row.wide {
                        plate(s.pages[row.indices[0]], at: row.indices[0], height: 200, e.homeCurrency)
                    } else {
                        pair(row, s, e.homeCurrency)
                    }
                }
            }
            .animation(MBMotion.fade, value: key)
        }
    }

    private func pair(_ row: LuxuryShelf.Row, _ s: LuxuryShowroomSummary, _ currency: Currency) -> some View {
        let stacks: Bool = type.isAccessibilitySize
        let layout: AnyLayout = stacks ? AnyLayout(VStackLayout(spacing: MB.Space.page)) : AnyLayout(HStackLayout(alignment: .top, spacing: MB.Space.l))
        return layout {
            ForEach(row.indices, id: \.self) { (i: Int) in tile(s.pages[i], at: i, currency) }
            if row.indices.count == 1 && !stacks { Color.clear.frame(maxWidth: .infinity, maxHeight: 1) }
        }
    }

    private func plate(_ p: LuxuryShowroomSummary.Page, at n: Int, height: CGFloat, _ currency: Currency) -> some View {
        piece(p, at: n) {
            LuxuryHeroPlate(source: p.photo, title: p.name, line: p.category + " \u{00B7} " + p.trend + " \u{00B7} " + currency.compact(p.upkeep) + " a month to keep",
                            price: currency.compact(p.price), tag: p.owned ? "In your vault" : nil, height: height)
        }
    }

    private func tile(_ p: LuxuryShowroomSummary.Page, at n: Int, _ currency: Currency) -> some View {
        piece(p, at: n) {
            LuxuryTile(source: p.photo, title: p.name, price: currency.compact(p.price),
                       lines: [currency.compact(p.upkeep) + " a month to keep", p.trend], tag: p.owned ? "In your vault" : nil)
        }
    }

    private func piece<Face: View>(_ p: LuxuryShowroomSummary.Page, at n: Int, @ViewBuilder face: () -> Face) -> some View {
        Button { MBHaptics.play(.tick); onOpen(p.id) } label: { face() }
            .buttonStyle(MBScalePressStyle())
            .accessibilityIdentifier(n == 0 ? "luxury-hero" : "luxury-piece-" + p.id)
    }

    private func openingRow(_ s: LuxuryShowroomSummary, _ currency: Currency) -> some View {
        MBRow(title: "Opens at a net worth of " + currency.compact(s.threshold), subtitle: "You are at " + currency.compact(s.netWorth) + ". Until then you can look around.",
              leading: { MBIconView(.diamond, size: 22, color: MB.brassHi) })
            .mbCard(lift: .flat)
            .accessibilityIdentifier("luxury-gate")
    }

    private var categoryChips: some View {
        MBHScroll {
            ForEach(["all"] + Luxury.categories.map { $0.id }, id: \.self) { (id: String) in
                MBChip(title: id == "all" ? "All" : (Luxury.categories.first { $0.id == id }?.name ?? id), isSelected: category == id) {
                    MBHaptics.play(.select)
                    category = id
                }
            }
        }
    }
}
