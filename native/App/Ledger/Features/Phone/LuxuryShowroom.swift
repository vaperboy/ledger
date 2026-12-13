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
                categoryChips
                HStack {
                    Text(s.pages.count == 1 ? "1 piece" : "\(s.pages.count) pieces").mbText(.cardTitle)
                    Spacer(minLength: MB.Space.s)
                    Button(highFirst ? "Highest price first" : "Lowest price first") { MBHaptics.play(.select); highFirst.toggle() }
                        .buttonStyle(MBQuietButtonStyle())
                        .accessibilityIdentifier("luxury-sort")
                }
                ForEach(Array(s.pages.enumerated()), id: \.element.id) { (n: Int, p: LuxuryShowroomSummary.Page) in
                    Button { MBHaptics.play(.tick); onOpen(p.id) } label: { LuxuryCard(page: p, currency: e.homeCurrency) }
                        .buttonStyle(MBPressStyle())
                        .accessibilityIdentifier(n == 0 ? "luxury-hero" : "luxury-piece-" + p.id)
                }
            }
            .animation(MBMotion.fade, value: key)
        }
    }

    private func openingRow(_ s: LuxuryShowroomSummary, _ currency: Currency) -> some View {
        MBRow(title: "Opens at a net worth of " + currency.short(s.threshold), subtitle: "You are at " + currency.short(s.netWorth) + ". Until then you can look around.",
              leading: { MBIconView(.diamond, size: 22, color: MB.brassHi) })
            .padding(.horizontal, MB.Space.m)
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

struct LuxuryCard: View {
    var page: LuxuryShowroomSummary.Page
    var currency: Currency

    var body: some View {
        BrandPhotoCard(source: page.photo, kindLine: page.category,
                       status: page.owned ? (text: "In your vault", state: .ok) : nil, fallbackIcon: .diamond) {
            VStack(alignment: .leading, spacing: MB.Space.xs) {
                Text(page.name).mbText(.name).lineLimit(2)
                MBMoney(amount: page.price, currency: currency, role: .cardFigure, kind: .cost)
                Text(currency.short(page.upkeep) + " a month to keep").mbText(.caption)
                Text(page.trend).mbText(.caption, color: MB.inkSoft).lineLimit(2)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}
