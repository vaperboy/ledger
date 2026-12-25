import SwiftUI
import GameCore
import Countries
import Businesses
import Simulation

struct WorldNewsSummary: ScreenSummary {
    struct Item: Equatable, Sendable, Identifiable {
        var id: String
        var title: String
        var line: String
        var when: String
        var event: EventRead?
    }

    struct EventRead: Equatable, Sendable, Hashable, Identifiable {
        var id: String
        var title: String
        var timing: String
        var effect: String
        var cut: String?
        var chain: [Link]
        var since: String = ""
        var day: String = ""
        var progress: Double? = nil
        var companies: [Touch] = []
        var steps: [Step] = []
    }

    struct Touch: Equatable, Sendable, Hashable, Identifiable {
        var id: Int
        var name: String
        var line: String
    }

    struct Step: Equatable, Sendable, Hashable, Identifiable {
        enum Target: Equatable, Sendable, Hashable {
            case suppliers(Int)
            case company(Int)
            case make(String)
        }

        var id: String
        var title: String
        var line: String
        var target: Target
    }

    struct Link: Equatable, Sendable, Hashable, Identifiable {
        var id: String
        var name: String
        var reason: String
        var change: Double
    }

    var items: [Item]

    static func make(_ e: GameEngine) -> WorldNewsSummary {
        var happening: [Item] = []
        var bank: [Item] = []
        var warnings: [Item] = []
        let home: String = e.state.homeCountryCode
        let own: Set<String> = Set(e.state.companies.map { (c: Company) -> String in c.countryCode }).union([home])
        let ordered: [Country] = e.data.countries.countries.sorted { (a: Country, b: Country) -> Bool in
            own.contains(a.code) != own.contains(b.code) ? own.contains(a.code) : a.name < b.name
        }
        for country in ordered {
            guard let economy = e.countryEconomy(country.code) else { continue }
            for event in economy.events {
                let read: EventRead = self.read(event, economy: economy, country: country, engine: e)
                happening.append(Item(id: read.id, title: read.title, line: event.effect, when: read.since.isEmpty ? event.timing : read.since, event: read))
            }
            if abs(economy.policyRate - economy.previousRate) > 0.0001 {
                let name: String = country.pack["authorities"]["cb"].string
                let way: String = economy.policyRate > economy.previousRate ? "raises" : "cuts"
                bank.append(Item(id: country.code + "rate", title: "\(name) \(way) interest",
                                 line: "\(Figures.percent(economy.previousRate, decimals: 2)) to \(Figures.percent(economy.policyRate, decimals: 2)) in \(country.name)",
                                 when: "", event: nil))
            }
            if let warning = economy.warning {
                warnings.append(Item(id: country.code + "warning", title: country.name, line: warning, when: economy.word, event: nil))
            }
        }
        return WorldNewsSummary(items: happening + bank + warnings)
    }

    static func read(_ event: CountryEconomy.Event, economy: CountryEconomy, country: Country, engine: GameEngine, now: Date = Date()) -> EventRead {
        let hit: Set<String> = Set(event.goods)
        let chain: [Link] = economy.moves
            .filter { (m: CountryEconomy.Move) -> Bool in hit.contains(m.good) || hit.contains(m.input) || m.reason == event.kind }
            .compactMap { (m: CountryEconomy.Move) -> Link? in
                m.line(name: MarketWords.good).map { (reason: String) -> Link in Link(id: m.good, name: MarketWords.good(m.good), reason: reason, change: m.change) }
            }
        let cut: String? = event.supply > 0 && event.supply < 1 ? "\(Figures.percent(1 - event.supply, decimals: 0)) less is made" : nil
        var read = EventRead(id: country.code + event.kind + event.goods.joined(), title: event.title(country: country.name, name: MarketWords.good),
                             timing: event.timing, effect: event.effect, cut: cut, chain: chain)
        let day: TimeInterval = 86_400
        if event.startsIn > 0 {
            read.since = "From " + date(now.addingTimeInterval(Double(event.startsIn) * day))
        } else if event.total > 0 {
            let elapsed: Int = max(0, event.total - event.stepsLeft)
            read.since = "Since " + date(now.addingTimeInterval(-Double(elapsed) * day))
            read.day = "Day \(min(elapsed + 1, event.total)) of about \(event.total)"
            read.progress = min(1, Double(elapsed) / Double(event.total))
        }
        let goods: [String] = event.goods + chain.map(\.id)
        let touched: [TouchedCompany] = engine.companiesTouched(goods: goods, countryCode: country.code)
        read.companies = touched.map { (c: TouchedCompany) -> Touch in
            var parts: [String] = []
            if !c.buys.isEmpty { parts.append("Pays more for " + names(c.buys)) }
            if !c.makes.isEmpty { parts.append("Can sell " + names(c.makes) + " for more") }
            return Touch(id: c.id, name: c.name, line: parts.joined(separator: ". "))
        }
        var steps: [Step] = []
        for c in touched {
            if !c.buys.isEmpty {
                steps.append(Step(id: "stock\(c.id)", title: "Stock up", line: "\(c.name)'s suppliers of \(names(c.buys))", target: .suppliers(c.id)))
            }
            if !c.makes.isEmpty {
                steps.append(Step(id: "sell\(c.id)", title: "Sell while it is dear", line: c.name, target: .company(c.id)))
            }
        }
        for good in event.goods.prefix(2) {
            if let recipe = engine.madeHereRecipe(GoodID(rawValue: good)) {
                steps.append(Step(id: "make" + good, title: "Make your own \(MarketWords.good(good).lowercased())", line: "See what it takes and earns", target: .make(recipe)))
            }
        }
        read.steps = Array(steps.prefix(4))
        return read
    }

    private static func date(_ d: Date) -> String { d.formatted(.dateTime.day().month(.wide)) }

    private static func names(_ goods: [GoodID]) -> String { goods.map { (g: GoodID) -> String in MarketWords.good(g.rawValue).lowercased() }.joined(separator: ", ") }
}

struct WorldNewsPage: View {
    @Environment(GameStore.self) private var store
    @State private var event: WorldNewsSummary.EventRead?

    var body: some View {
        if let s = store.summary("world.news", { WorldNewsSummary.make($0) }) {
            MBScroll {
                if s.items.isEmpty {
                    MBEmptyState(drawing: .emptyNews, title: "Nothing is happening in the world economy right now.", action: nil)
                        .frame(maxWidth: .infinity, minHeight: 320)
                } else {
                    LazyVStack(spacing: 0) {
                        ForEach(s.items) { (item: WorldNewsSummary.Item) in row(item) }
                    }
                    .mbCard()
                }
            }
            .accessibilityIdentifier("world-news")
            .navigationDestination(item: $event) { (e: WorldNewsSummary.EventRead) in WorldEventPage(event: e) }
        }
    }

    @ViewBuilder private func row(_ item: WorldNewsSummary.Item) -> some View {
        let content = MBRow(title: item.title, subtitle: item.line, chevron: item.event != nil) {
            Text(item.when).mbText(.caption, color: MB.inkSoft).multilineTextAlignment(.trailing)
        }
        if let read = item.event {
            Button { event = read } label: { content }
                .buttonStyle(MBRowButtonStyle())
                .accessibilityIdentifier("world-news-\(item.id)")
        } else {
            content.accessibilityIdentifier("world-news-\(item.id)")
        }
    }
}

struct WorldEventPage: View {
    let event: WorldNewsSummary.EventRead
    @Environment(GameStore.self) private var store

    var body: some View {
        MBScroll {
            VStack(alignment: .leading, spacing: MB.Space.s) {
                HStack(alignment: .firstTextBaseline) {
                    Text(event.timing).mbText(.caption, color: MB.inkSoft)
                    Spacer(minLength: MB.Space.s)
                    if let cut = event.cut { Text(cut).mbText(.bodyStrong, color: MB.ink) }
                }
                Text(event.effect).mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                if let progress = event.progress {
                    MBProgressBar(fraction: progress, tint: MB.brass)
                    HStack {
                        Text(event.since).mbText(.caption, color: MB.inkSoft)
                        Spacer(minLength: MB.Space.s)
                        Text(event.day).mbText(.caption, color: MB.inkSoft)
                    }
                } else if !event.since.isEmpty {
                    Text(event.since).mbText(.caption, color: MB.inkSoft)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .mbCard()
            .accessibilityElement(children: .combine)
            if !event.chain.isEmpty {
                VStack(alignment: .leading, spacing: MB.Space.s) {
                    Text("How it reaches you").mbText(.cardTitle, color: MB.ink)
                    ForEach(Array(event.chain.enumerated()), id: \.element.id) { (index: Int, link: WorldNewsSummary.Link) in
                        MBRow(title: link.name, subtitle: link.reason) {
                            Text("\(index + 1)").mbText(.bodyStrong, color: MB.brass).mbSlotWell(radius: MBRowMetrics.slot / 2)
                        } trailing: {
                            Text(Figures.percentChange(link.change, decimals: 0)).mbText(.rowFigure, color: link.change > 0 ? MB.loss : MB.gain)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .mbCard()
            }
            if !event.companies.isEmpty {
                VStack(alignment: .leading, spacing: MB.Space.s) {
                    Text("What it means for your companies").mbText(.cardTitle, color: MB.ink)
                    ForEach(event.companies) { (c: WorldNewsSummary.Touch) in
                        MBRow(title: c.name, subtitle: c.line)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .mbCard()
                .accessibilityIdentifier("world-event-companies")
            }
            if !event.steps.isEmpty {
                VStack(alignment: .leading, spacing: MB.Space.s) {
                    Text("What you can do").mbText(.cardTitle, color: MB.ink)
                    ForEach(event.steps) { (step: WorldNewsSummary.Step) in
                        Button { take(step.target) } label: { MBRow(title: step.title, subtitle: step.line, chevron: true) }
                            .buttonStyle(MBRowButtonStyle())
                            .accessibilityIdentifier("world-step-\(step.id)")
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .mbCard()
            }
        }
        .mbScreen(title: event.title, subtitle: "World news", accent: MBAccent.civic)
    }

    private func take(_ target: WorldNewsSummary.Step.Target) {
        MBHaptics.play(.tick)
        switch target {
        case .suppliers(let id): store.openCompany(id, section: .suppliers)
        case .company(let id): store.openCompany(id)
        case .make(let recipe): store.push(.productionPlan(recipe))
        }
    }
}

enum WorldPageTab: String, CaseIterable, Hashable {
    case countries = "Countries", trade = "Trade", news = "News"
}

struct WorldEconomyScreen: View {
    @Environment(GameStore.self) private var store
    @State private var tab: WorldPageTab = .countries
    @State private var route: MarketRoute?

    var body: some View {
        VStack(spacing: 0) {
            MBSegmented(selection: $tab, items: WorldPageTab.allCases, title: { (t: WorldPageTab) -> String in t.rawValue },
                        label: "World sections", identifier: { (t: WorldPageTab) -> String in "world-tab-\(t.rawValue)" })
                .padding(.horizontal, MB.Space.page)
                .padding(.bottom, MB.Space.s)
            MBPager(items: WorldPageTab.allCases, selection: $tab) { (t: WorldPageTab) in
                switch t {
                case .countries: WorldCountriesPage(open: { (r: MarketRoute) in route = r })
                case .trade: WorldTradePage()
                case .news: WorldNewsPage()
                }
            }
        }
        .mbScreen(title: "World", subtitle: "\(store.engine?.data.countries.countries.count ?? 0) countries", accent: MBAccent.civic)
        .navigationDestination(item: $route) { (r: MarketRoute) in MarketDestination(route: r) }
    }
}
