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

extension LuxuryShowroomSummary {
    @MainActor func fronted(width: CGFloat, scale: CGFloat) -> LuxuryShowroomSummary {
        guard let i = pages.firstIndex(where: { (p: Page) -> Bool in LuxuryFit.spans(pixels: LuxuryFit.pixels(p.photo), width: width, scale: scale) }), i > 0 else { return self }
        var next: [Page] = pages
        next.insert(next.remove(at: i), at: 0)
        return LuxuryShowroomSummary(pages: next, open: open, threshold: threshold, netWorth: netWorth)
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
    var onVault: () -> Void
    @State private var filtering = false
    @State private var category = "all"
    @State private var highFirst = true
    @State private var position = ScrollPosition(edge: .top)

    @State private var coverWidth: CGFloat = 390
    @State private var coverTall: CGFloat = LuxuryFit.coverHeight
    @Environment(\.displayScale) private var scale

    private var key: String { category + (highFirst ? "-high" : "-low") }

    var body: some View {
        if let made = store.summary("luxury.showroom." + key, { (e: GameEngine) -> LuxuryShowroomSummary in
            LuxuryShowroomSummary.make(e, category: category, highFirst: highFirst)
        }), let e = store.engine {
            let s: LuxuryShowroomSummary = category == "all" ? made.fronted(width: coverWidth, scale: scale) : made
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
                    VStack(spacing: MB.Space.l) {
                        if !s.open { openingRow(s, e.homeCurrency) }
                        LuxurySections(pieces: LuxurySections.total, tab: .showroom, show: { (t: LuxuryView.Tab) in if t == .vault { onVault() } }, filter: { filtering = true })
                        if category != "all" {
                            MBChip(title: LuxuryShelf.tabTitle(category, name: categoryName(category)), icon: .close, isSelected: true) { category = "all" }
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        shelf(s, e.homeCurrency)
                    }
                    .padding(.horizontal, MB.Space.xl)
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
            .mbSheet(isPresented: $filtering, title: "Filter", detent: .page) {
                filterPage(count: s.pages.count)
            }
        }
    }

    private func passedAt(_ source: ArtSource?, top: CGFloat) -> CGFloat {
        let box = CGSize(width: coverWidth, height: LuxuryFit.coverHeight)
        return LuxuryFit.fills(pixels: LuxuryFit.pixels(source), box: box, scale: scale) ? coverTall - top : MB.Space.s
    }

    private func shelf(_ s: LuxuryShowroomSummary, _ currency: Currency) -> some View {
        LazyVStack(spacing: MB.Space.xl) {
            if category == "all" || s.brands.isEmpty {
                rows(Array(s.pages.dropFirst()), currency)
            } else {
                ForEach(s.brands) { (b: LuxuryShowroomSummary.Brand) in
                    LuxuryBrandHeading(name: b.id)
                        .accessibilityIdentifier("luxury-brand-" + b.id)
                    rows(b.pages, currency)
                }
            }
        }
    }

    private func rows(_ pages: [LuxuryShowroomSummary.Page], _ currency: Currency) -> some View {
        ForEach(LuxuryShelf.rows(count: pages.count + 1, wides: false)) { (row: LuxuryShelf.Row) in
            pair(row, pages, currency)
        }
    }

    private func categoryName(_ id: String) -> String { Luxury.categories.first { $0.id == id }?.name ?? id }

    private func filterPage(count: Int) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("What do you want to see?")
                .font(MBFont.custom(size: 28, weight: 500, figure: false, relativeTo: .title1, type: type, family: .bodoni))
                .fixedSize(horizontal: false, vertical: true)
                .padding(.bottom, MB.Space.m)
                .accessibilityAddTraits(.isHeader)
            filterRow("all", "Everything", LuxurySections.total)
            ForEach(Luxury.categories, id: \.id) { c in filterRow(c.id, c.name, c.items.count) }
            Text("Order").mbText(.bodyStrong, color: MB.inkSoft)
                .padding(.top, MB.Space.page)
                .padding(.bottom, MB.Space.s)
            WrapRow(spacing: MB.Space.s) {
                order("Highest price first", high: true)
                order("Lowest price first", high: false)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbSheetFooter {
            Button(count == 1 ? "Show 1 piece" : "Show \(count) pieces") { filtering = false }
                .buttonStyle(MBPrimaryButtonStyle(size: .large))
                .accessibilityIdentifier("luxury-filter-show")
        }
    }

    private func filterRow(_ id: String, _ title: String, _ number: Int) -> some View {
        let on: Bool = category == id
        return Button {
            MBHaptics.play(.select)
            category = id
        } label: {
            HStack(spacing: MB.Space.m) {
                Text(title).mbText(.body, color: on ? MB.brass : MB.ink)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: MB.Space.s)
                Text("\(number)").mbText(.caption, color: on ? MB.brass : MB.inkSoft)
            }
            .frame(maxWidth: .infinity, minHeight: MB.Space.touch + MB.Space.xs, alignment: .leading)
            .overlay(alignment: .bottom) { MBHairline() }
            .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
        .accessibilityIdentifier("luxury-category-" + id)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func order(_ title: String, high: Bool) -> some View {
        let on: Bool = highFirst == high
        return Button {
            MBHaptics.play(.select)
            highFirst = high
        } label: {
            Text(title).mbText(.body, color: on ? palette.look.onAccent : MB.ink)
                .padding(.horizontal, MB.Space.xl)
                .frame(minHeight: MB.Space.touch)
                .background(Rectangle().fill(on ? palette.look.accent : palette.look.ink.opacity(0.08)))
                .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
        .accessibilityIdentifier(high ? "luxury-sort-high" : "luxury-sort")
        .accessibilityAddTraits(on ? .isSelected : [])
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
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text("You can look, not buy yet.")
                .font(MBFont.custom(size: 22, weight: 500, figure: false, relativeTo: .title2, type: type, family: .bodoni))
                .fixedSize(horizontal: false, vertical: true)
            Text("It opens when you are worth " + currency.compact(s.threshold) + ". You are worth " + currency.compact(s.netWorth) + " now.")
                .mbText(.caption, color: MB.inkSoft)
                .fixedSize(horizontal: false, vertical: true)
            RankBar(fraction: s.threshold > 0 ? s.netWorth / s.threshold : 0, height: MB.Space.xs)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("luxury-gate")
    }
}

struct LuxurySections: View {
    let pieces: Int
    let tab: LuxuryView.Tab
    let show: (LuxuryView.Tab) -> Void
    var filter: (() -> Void)? = nil
    @Environment(\.mbPalette) private var palette

    static var total: Int { Luxury.categories.reduce(0) { $0 + $1.items.count } }

    var body: some View {
        HStack(spacing: MB.Space.m) {
            HStack(spacing: 0) {
                segment(pieces == 1 ? "1 piece" : "\(pieces) pieces", .showroom, id: "luxury-tab-showroom")
                segment("Your vault", .vault, id: "luxury-tab-vault")
                    .mbReceiptTarget("luxury-tab-vault")
            }
            .padding(MB.Space.snug)
            .background(Rectangle().fill(palette.look.ink.opacity(0.08)))
            if let filter {
                Button {
                    MBHaptics.play(.tick)
                    filter()
                } label: {
                    Text("Filter").mbText(.body)
                        .mbOneLine()
                        .padding(.horizontal, MB.Space.l)
                        .frame(minHeight: MB.Space.touch + MB.Space.snug * 2)
                        .background(Rectangle().fill(palette.look.ink.opacity(0.08)))
                        .contentShape(Rectangle())
                }
                .buttonStyle(MBPressStyle())
                .accessibilityIdentifier("luxury-filter")
            }
        }
    }

    private func segment(_ title: String, _ value: LuxuryView.Tab, id: String) -> some View {
        let on: Bool = tab == value
        return Button {
            guard !on else { return }
            show(value)
        } label: {
            Text(title).mbText(.body, color: on ? palette.look.onAccent : MB.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .frame(maxWidth: .infinity, minHeight: MB.Space.touch)
                .background(Rectangle().fill(on ? palette.look.accent : Color.clear))
                .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
        .accessibilityIdentifier(id)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}
