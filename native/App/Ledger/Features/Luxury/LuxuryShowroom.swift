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
        let brand: String
    }

    struct Brand: Equatable, Sendable, Identifiable {
        let id: String
        let pages: [Page]
    }

    let pages: [Page]
    let open: Bool
    let threshold: Double
    let netWorth: Double

    var brands: [Brand] {
        guard !pages.isEmpty, pages.allSatisfy({ (p: Page) -> Bool in !p.brand.isEmpty }) else { return [] }
        let shelved: [Page] = Array(pages.dropFirst())
        var order: [String] = []
        for p in shelved where !order.contains(p.brand) { order.append(p.brand) }
        return order.map { (name: String) -> Brand in Brand(id: name, pages: shelved.filter { (p: Page) -> Bool in p.brand == name }) }
    }

    static func make(_ e: GameEngine, category: String, highFirst: Bool) -> LuxuryShowroomSummary {
        let owned: Set<String> = Set(e.luxuryPieces.map { $0.item.id })
        let all: [(Luxury.Item, String)] = Luxury.categories
            .filter { category == "all" || $0.id == category }
            .flatMap { c in c.items.map { ($0, c.name) } }
        let sorted: [(Luxury.Item, String)] = all.sorted { highFirst ? $0.0.price > $1.0.price : $0.0.price < $1.0.price }
        let pages: [Page] = sorted.map { (it: Luxury.Item, name: String) in
            Page(id: it.id, name: it.name, category: name, trend: it.trend, percent: LuxuryFacts.percent(it.growth), growth: it.growth,
                 price: e.luxuryPrice(itemID: it.id), upkeep: it.monthlyUpkeep, owned: owned.contains(it.id), photo: ArtLibrary.luxurySource(itemID: it.id), brand: it.brand)
        }
        return LuxuryShowroomSummary(pages: pages, open: e.luxuryOpen, threshold: e.luxuryGateThreshold, netWorth: e.netWorth.total)
    }
}

struct LuxuryShowroom: View {
    @Environment(GameStore.self) var store
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.mbPalette) private var palette
    @Environment(\.mbTabTopTap) private var topTap
    var top: CGFloat
    var onPassed: (Bool) -> Void
    var onOpen: (String) -> Void
    @State private var category = "all"
    @State private var highFirst = true
    @State private var position = ScrollPosition(edge: .top)

    @State private var coverWidth: CGFloat = 390
    @State private var coverTall: CGFloat = LuxuryFit.coverHeight
    @Environment(\.displayScale) private var scale

    private var key: String { category + (highFirst ? "-high" : "-low") }

    var body: some View {
        if let s = store.summary("luxury.showroom." + key, { (e: GameEngine) -> LuxuryShowroomSummary in
            LuxuryShowroomSummary.make(e, category: category, highFirst: highFirst)
        }), let e = store.engine {
            let edge: CGFloat = passedAt(s.pages.first?.photo, top: top)
            ScrollView {
                LazyVStack(spacing: MB.Space.l) {
                    if let first = s.pages.first {
                        cover(first, e.homeCurrency)
                            .onGeometryChange(for: CGSize.self) { (g: GeometryProxy) -> CGSize in g.size } action: { (now: CGSize) in
                                coverWidth = now.width
                                coverTall = now.height
                            }
                    }
                    categoryTabs
                    shelf(s, e.homeCurrency).padding(.horizontal, MB.Space.xl)
                }
                .frame(maxWidth: 560)
                .frame(maxWidth: .infinity)
            }
            .scrollIndicators(.hidden)
            .scrollPosition($position)
            .contentMargins(.bottom, MB.Space.l, for: .scrollContent)
            .onChange(of: topTap) { _, _ in withAnimation(MBMotion.enter) { position.scrollTo(edge: .top) } }
            .onScrollGeometryChange(for: Bool.self) { (g: ScrollGeometry) -> Bool in g.contentOffset.y > edge } action: { (_: Bool, passed: Bool) in
                onPassed(passed)
            }
            .animation(MBMotion.fade, value: key)
        }
    }

    private func passedAt(_ source: ArtSource?, top: CGFloat) -> CGFloat {
        let box = CGSize(width: coverWidth, height: LuxuryFit.coverHeight)
        return LuxuryFit.fills(pixels: LuxuryFit.pixels(source), box: box, scale: scale) ? coverTall - top : MB.Space.s
    }

    private func shelf(_ s: LuxuryShowroomSummary, _ currency: Currency) -> some View {
        LazyVStack(spacing: MB.Space.xl) {
            if s.brands.isEmpty {
                let pieces: [LuxuryShowroomSummary.Page] = Array(s.pages.dropFirst())
                let laid: [LuxuryShelf.Row] = LuxuryShelf.rows(count: pieces.count + 1, wides: true)
                if let first = laid.first { place(first, pieces, currency) }
                gate(s, currency)
                ForEach(laid.dropFirst()) { (row: LuxuryShelf.Row) in place(row, pieces, currency) }
            } else {
                ForEach(Array(s.brands.enumerated()), id: \.element.id) { (i: Int, b: LuxuryShowroomSummary.Brand) in
                    LuxuryBrandHeading(name: b.id)
                        .accessibilityIdentifier("luxury-brand-" + b.id)
                    rows(b.pages, currency)
                    if i == 0 { gate(s, currency) }
                }
            }
            if s.brands.isEmpty && s.pages.count < 2 { gate(s, currency) }
            count(s)
        }
    }

    @ViewBuilder private func gate(_ s: LuxuryShowroomSummary, _ currency: Currency) -> some View {
        if !s.open { openingRow(s, currency) }
    }

    @ViewBuilder private func place(_ row: LuxuryShelf.Row, _ pages: [LuxuryShowroomSummary.Page], _ currency: Currency) -> some View {
        if row.wide {
            plate(pages[row.indices[0] - 1], at: row.indices[0], currency)
        } else {
            pair(row, pages, currency)
        }
    }

    private func rows(_ pages: [LuxuryShowroomSummary.Page], _ currency: Currency) -> some View {
        ForEach(LuxuryShelf.rows(count: pages.count + 1, wides: true)) { (row: LuxuryShelf.Row) in
            place(row, pages, currency)
        }
    }

    private func count(_ s: LuxuryShowroomSummary) -> some View {
        let layout: AnyLayout = type.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: MB.Space.s)) : AnyLayout(HStackLayout(spacing: MB.Space.s))
        return layout {
            Text(s.pages.count == 1 ? "1 piece" : "\(s.pages.count) pieces").mbText(.cardTitle)
                .frame(maxWidth: .infinity, alignment: .leading)
            Button(highFirst ? "Highest price first" : "Lowest price first") { MBHaptics.play(.select); highFirst.toggle() }
                .buttonStyle(MBQuietButtonStyle(textOnly: true))
                .accessibilityIdentifier("luxury-sort")
        }
    }

    private func cover(_ p: LuxuryShowroomSummary.Page, _ currency: Currency) -> some View {
        piece(p, at: 0) {
            LuxuryCover(source: p.photo, title: p.name, line: p.category,
                        price: currency.compact(p.price), tag: p.owned ? "In your vault" : nil, height: LuxuryFit.coverHeight,
                        width: coverWidth, top: top)
        }
    }

    private func pair(_ row: LuxuryShelf.Row, _ pages: [LuxuryShowroomSummary.Page], _ currency: Currency) -> some View {
        let stacks: Bool = type.isAccessibilitySize
        let layout: AnyLayout = stacks ? AnyLayout(VStackLayout(spacing: MB.Space.xl)) : AnyLayout(HStackLayout(alignment: .top, spacing: MB.Space.l))
        return layout {
            ForEach(row.indices, id: \.self) { (i: Int) in tile(pages[i - 1], at: i, currency) }
            if row.indices.count == 1 && !stacks { Color.clear.frame(maxWidth: .infinity, maxHeight: 1) }
        }
    }

    private func plate(_ p: LuxuryShowroomSummary.Page, at n: Int, _ currency: Currency) -> some View {
        piece(p, at: n) {
            LuxuryHeroPlate(source: p.photo, title: p.name, line: p.category,
                            price: currency.compact(p.price), tag: p.owned ? "In your vault" : nil, height: 220)
        }
    }

    private func tile(_ p: LuxuryShowroomSummary.Page, at n: Int, _ currency: Currency) -> some View {
        piece(p, at: n) {
            LuxuryTile(source: p.photo, title: p.name, price: currency.compact(p.price),
                       lines: [], tag: p.owned ? "In your vault" : nil)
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
            .overlay(alignment: .top) { MBHairline() }
            .overlay(alignment: .bottom) { MBHairline() }
            .accessibilityIdentifier("luxury-gate")
    }

    private var categoryTabs: some View {
        ScrollView(.horizontal) {
            HStack(spacing: MB.Space.l) {
                ForEach(LuxuryShelf.tabs(Luxury.categories.map { $0.id }), id: \.self) { (id: String) in categoryTab(id) }
            }
        }
        .contentMargins(.horizontal, MB.Space.xl, for: .scrollContent)
        .scrollIndicators(.hidden)
    }

    private func categoryTab(_ id: String) -> some View {
        let title: String = LuxuryShelf.tabTitle(id, name: Luxury.categories.first { $0.id == id }?.name ?? id)
        let on: Bool = category == id
        return Button {
            MBHaptics.play(.select)
            category = id
        } label: {
            Text(title).mbText(.body, color: on ? MB.ink : MB.inkSoft)
                .fixedSize()
                .frame(minWidth: MB.Space.touch, minHeight: MB.Space.touch)
                .overlay(alignment: .bottom) {
                    Rectangle().fill(palette.look.accent).frame(height: MB.Stroke.hair).opacity(on ? 1 : 0)
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
        .accessibilityIdentifier("luxury-category-" + id)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}
