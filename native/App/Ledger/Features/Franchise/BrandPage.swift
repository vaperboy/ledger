import SwiftUI
import Charts
import GameCore
import Countries
import Businesses
import Simulation

struct BrandBlock: View {
    var line: FranchiseShelfSummary.Line
    var hero = false

    private var status: String? {
        switch line.status {
        case "pending": return "Application sent"
        case "invited": return "They want to talk"
        case "agreed": return "Terms agreed"
        case "refused": return "Turned down for now"
        default: return line.open ? nil : "Not open to you yet"
        }
    }

    var body: some View {
        let pair = PosterColours.pair(at: EmblemCatalog.hash(line.brand.id))
        VStack(alignment: hero ? .center : .leading, spacing: MB.Space.xs) {
            Text(line.brand.name).mbText(hero ? .pageTitle : .storyTitle, color: .white).lineLimit(2).multilineTextAlignment(hero ? .center : .leading)
            if !hero { Spacer(minLength: MB.Space.l) }
            Text("\(line.entryText) to join, \(line.royaltyText) of sales").mbText(.caption, color: .white)
            if let status { Text(status).mbText(.caption, color: .white).bold() }
        }
        .padding(MB.Space.l)
        .frame(maxWidth: .infinity, minHeight: hero ? 180 : 110, alignment: hero ? .center : .leading)
        .background(LinearGradient(colors: [pair.0, pair.1], startPoint: .topLeading, endPoint: .bottomTrailing))
        .clipShape(RoundedRectangle(cornerRadius: hero ? 0 : MB.Radius.card, style: .continuous))
        .padding(.horizontal, hero ? -MB.Space.page : 0)
        .accessibilityElement(children: .combine)
    }
}

struct BrandPage: View {
    @Environment(GameStore.self) var store
    var brandID: String
    @State private var signing = false

    var body: some View {
        MBScroll {
            if let e = store.engine, let b = e.franchiseBrand(brandID),
               let shelf = store.memo("summary.franchiseShelf", { (g: GameEngine) -> FranchiseShelfSummary in FranchiseShelfSummary.make(g) }),
               let line = shelf.lines.first(where: { $0.id == brandID }) {
                BrandBlock(line: line, hero: true)
                Text("\(b.tierDescription), \(b.units) \(b.units == 1 ? "shop" : "shops")").mbText(.caption, color: MB.inkSoft)
                    .frame(maxWidth: .infinity, alignment: .leading)
                CityPageHeading(title: "Open a \((e.data.catalog[b.tradeID]?.name ?? "business").lowercased()) people know",
                                text: "You run the shop. \(b.name) lends you its name, for a price.")
                HStack(alignment: .top, spacing: MB.Space.m) {
                    FranchiseHalfTile(label: "to join, paid once", value: line.entryText)
                    FranchiseHalfTile(label: "of all you sell", value: Figures.percent(b.royalty + b.marketingFund, decimals: 1))
                    FranchiseHalfTile(label: "you promise to stay", value: "\(b.termYears) \(b.termYears == 1 ? "year" : "years")")
                }
                door("Brand or your own name?", "See the money side by side", id: "franchise-compare") { BrandComparePage(brandID: brandID) }
                door("What \(b.name) decides", "You run it. The brand sets the look.", id: "franchise-decides") { BrandDecidesPage(brandID: brandID) }
                FranchiseBrandRow(line: line, onApply: { _ in signing = true }, onOwn: { openOwn(b.tradeID) })
            } else {
                MBEmptyState.nothingFound(title: "This brand no longer takes people on")
            }
        }
        .navigationDestination(isPresented: $signing) {
            if let b = store.engine?.franchiseBrand(brandID) {
                PaperSignPage(title: "Franchise application", heading: "Ask to join \(b.name)") {
                    FranchiseApplySheet(draft: FranchiseApplyDraft(id: b.id, name: b.name)) { signing = false }
                }
                .environment(store)
            }
        }
        .mbScreen(title: store.engine?.franchiseBrand(brandID)?.name ?? "Brand", showsBack: true)
    }

    private func openOwn(_ tradeID: String) {
        MBHaptics.play(.tick)
        store.foundingTrade = tradeID
        store.popToRoot(store.tab)
        store.push(.newCompany)
    }

    private func door<D: View>(_ title: String, _ detail: String, id: String, @ViewBuilder to: () -> D) -> some View {
        NavigationLink(destination: to()) {
            MBRow(title: title, subtitle: detail, chevron: true)
        }
        .buttonStyle(MBRowButtonStyle())
        .accessibilityIdentifier(id)
    }
}

struct BrandComparePage: View {
    @Environment(GameStore.self) var store
    @Environment(\.dismiss) private var dismiss
    var brandID: String
    @State private var comparison: FranchiseComparison?
    @State private var tried = false
    @State private var years = 3

    var body: some View {
        MBScroll {
            if let e = store.engine, let b = e.franchiseBrand(brandID) {
                compare(b, e.homeCurrency)
            }
        }
        .mbScreen(title: "Brand or own name?", showsBack: true)
        .task(id: brandID) { await load() }
    }

    private func load() async {
        guard let e = store.engine else { tried = true; return }
        let id: String = brandID
        let made: FranchiseComparison? = await Task.detached(priority: .userInitiated) { e.franchiseTrial(brandID: id)?.run() }.value
        if !Task.isCancelled {
            comparison = made.flatMap { $0.weeks > 1 ? $0 : nil }
            tried = true
        }
    }

    @ViewBuilder private func compare(_ b: FranchiseBrands.Brand, _ cur: Currency) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            if let c = comparison {
                let week: Int = min(c.weeks - 1, years * 52)
                CityPageHeading(title: verdictTitle(b, c, week, cur))
                Chart {
                    ForEach(Array(stride(from: 0, through: week, by: 4)), id: \.self) { (w: Int) in
                        LineMark(x: .value("Week", w), y: .value("Money", c.money(brandSide: true, week: w)), series: .value("Side", b.name))
                            .foregroundStyle(MB.brass)
                        LineMark(x: .value("Week", w), y: .value("Money", c.money(brandSide: false, week: w)), series: .value("Side", "Own name"))
                            .foregroundStyle(MB.inkSoft)
                    }
                    RuleMark(y: .value("Paid back", 0)).foregroundStyle(MB.hairStrong)
                }
                .chartYAxis(.hidden)
                .chartXAxis(.hidden)
                .frame(height: 120)
                .accessibilityLabel("Money made over \(years) years, brand against own name")
                MBSegmented(selection: $years, items: Array(1...FranchiseTrial.years), title: { "\($0) \($0 == 1 ? "year" : "years")" }, label: "Years",
                            identifier: { "franchise-years-\($0)" })
                total(b.name, c, true, week, cur, MB.brass)
                total("Own name", c, false, week, cur, MB.inkSoft)
                Text("A test run with nobody steering it. Not a promise.").mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            } else if tried {
                Text("This trade cannot be tried out ahead here.").mbText(.caption, color: MB.inkSoft)
            } else {
                MBSkeletonCard(kind: .wide)
            }
            back(b)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func total(_ name: String, _ c: FranchiseComparison, _ brandSide: Bool, _ week: Int, _ cur: Currency, _ color: Color) -> some View {
        HStack(spacing: MB.Space.s) {
            Circle().fill(color).frame(width: 8, height: 8)
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                Text(name).mbText(.name)
                Text(c.paidBack(brandSide: brandSide).map { "Paid back in week \($0)" } ?? "Not paid back yet").mbText(.caption, color: MB.inkSoft)
            }
            Spacer(minLength: MB.Space.s)
            MBRollingFigure(value: c.money(brandSide: brandSide, week: week), currency: cur, role: .rowFigure, kind: .change, feedback: false)
        }
        .accessibilityElement(children: .combine)
    }

    private func verdictTitle(_ b: FranchiseBrands.Brand, _ c: FranchiseComparison, _ week: Int, _ cur: Currency) -> String {
        let gap: Double = c.money(brandSide: true, week: week) - c.money(brandSide: false, week: week)
        let lead: String = gap >= 0 ? "\(b.name) ends \(cur.compact(gap)) ahead" : "Your own name ends \(cur.compact(-gap)) ahead"
        return lead + " after \(week / 52) \(week / 52 == 1 ? "year" : "years")"
    }

    private func back(_ b: FranchiseBrands.Brand) -> some View {
        Button("Back to \(b.name)") { dismiss() }
            .buttonStyle(MBSecondaryButtonStyle(size: .large))
            .accessibilityIdentifier("franchise-back")
    }
}

struct BrandDecidesPage: View {
    @Environment(GameStore.self) var store
    @Environment(\.dismiss) private var dismiss
    var brandID: String

    var body: some View {
        MBScroll {
            if let e = store.engine, let b = e.franchiseBrand(brandID), let rules = e.franchiseRules(brandID: brandID) {
                CityPageHeading(title: "You run it. \(b.name) sets the look.", text: "This holds for \(b.termYears) \(b.termYears == 1 ? "year" : "years").")
                decides(b, rules)
                Button("Back to \(b.name)") { dismiss() }
                    .buttonStyle(MBSecondaryButtonStyle(size: .large))
                    .accessibilityIdentifier("franchise-back")
            }
        }
        .mbScreen(title: "Who decides", showsBack: true)
    }

    private func decides(_ b: FranchiseBrands.Brand, _ rules: FranchiseRules) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            group("\(b.name) decides")
            row("Name on the sign", b.name)
            ForEach(rules.ways, id: \.self) { (w: String) in row(w, b.name) }
            if let channels = rules.channels {
                row("Adverts", channels.isEmpty ? b.name : "Only " + channels.joined(separator: ", "))
            }
            group("You pay")
            row("Fee on sales", Figures.percent(b.royalty, decimals: 1) + " of sales")
            row("Shared marketing fund", Figures.percent(b.marketingFund, decimals: 1) + " of sales")
            group("You decide")
            row("Place, team and hours", "Yours")
            row("Prices", "Yours")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func group(_ title: String) -> some View {
        Text(title).mbText(.cardTitle).padding(.top, MB.Space.m).padding(.bottom, MB.Space.xs)
    }

    private func row(_ title: String, _ value: String) -> some View {
        VStack(spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: MB.Space.s) {
                Text(title).mbText(.body).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: MB.Space.s)
                Text(value).mbText(.caption, color: value == "Yours" ? MB.gain : MB.inkSoft).multilineTextAlignment(.trailing)
            }
            .frame(minHeight: MB.Space.touch)
            MBHairline()
        }
        .accessibilityElement(children: .combine)
    }
}
