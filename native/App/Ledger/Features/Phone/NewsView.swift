import SwiftUI
import GameCore
import Businesses
import Simulation
import Countries

struct NewsLeadSummary: Equatable, Sendable {
    var headline: String
    var standfirst: String
    var brief: [String]
    var dateline: String
    var isBad: Bool
}

struct NewsStorySummary: Equatable, Sendable, Identifiable {
    var id: String
    var text: String
    var kicker: String
    var tone: String
    var dateText: String
}

struct NewsFrontSummary: ScreenSummary {
    var paperName: String
    var dateLine: String
    var weatherLine: String
    var weatherIcon: MBIcon
    var imageWord: String
    var lead: NewsLeadSummary?
    var week: [NewsStorySummary]
    var earlier: [NewsStorySummary]
    var edition: String
    var weatherOpen: Bool

    static func make(_ e: GameEngine) -> NewsFrontSummary {
        let f = e.weatherForecast(countryCode: e.state.homeCountryCode)
        let place: String = WeatherCity.name(e, e.state.homeCountryCode)
        let weatherLine: String = WeatherText.word(f.now.kind) + ", " + WeatherText.deg(f.now.temperature) + " in " + place
        let news: [NewsItem] = e.news
        let thisWeek: [NewsItem] = news.filter { $0.week == e.state.week }.sorted { ($0.tone == "bad" ? 0 : 1) < ($1.tone == "bad" ? 0 : 1) }
        let older: [NewsItem] = news.filter { $0.week != e.state.week }
        var lead: NewsLeadSummary?
        var skipText: String?
        let plain: (NewsItem) -> Bool = { (n: NewsItem) -> Bool in !n.text.hasPrefix("Tip: ") }
        let current: NewsItem? = thisWeek.first(where: plain)
        let page: Press.FrontPage? = e.frontPages.sorted(by: { $0.week > $1.week }).first(where: { (f: Press.FrontPage) -> Bool in !f.headline.hasPrefix("Tip: ") })
        if let p = page, p.week >= e.state.week || current == nil {
            let side: [String] = p.side.filter { (t: String) -> Bool in !t.hasPrefix("Tip: ") }.map { e.displayText($0) }
            let bad: Bool = news.contains { (n: NewsItem) -> Bool in n.tone == "bad" && (n.text == p.headline || n.text == e.displayText(p.headline)) }
            lead = NewsLeadSummary(headline: e.displayText(p.headline), standfirst: e.displayText(p.deck), brief: side,
                                   dateline: "Front page · " + GameCalendar.dateString(week: p.week, dayOffset: p.week == e.state.week ? e.state.day : 0), isBad: bad)
            skipText = e.displayText(p.headline)
        } else if let n = current ?? older.first(where: plain) ?? thisWeek.first ?? older.first {
            lead = NewsLeadSummary(headline: n.text, standfirst: "", brief: [],
                                   dateline: "Top story · " + GameCalendar.dateString(week: n.week, dayOffset: n.week == e.state.week ? e.state.day : 0), isBad: n.tone == "bad")
            skipText = n.text
        }
        var week: [NewsStorySummary] = []
        var earlier: [NewsStorySummary] = []
        if let lead {
            let shown: Set<String> = Set(([skipText ?? lead.headline] + lead.brief).map { (t: String) -> String in NewsText.subject(t) })
            week = thisWeek.filter { (n: NewsItem) -> Bool in !shown.contains(NewsText.subject(n.text)) }.map { story($0) }
            earlier = older.filter { $0.text != skipText }.map { story($0) }
        }
        return NewsFrontSummary(
            paperName: e.paperName,
            dateLine: GameCalendar.dateString(week: e.state.week, dayOffset: e.state.day),
            weatherLine: weatherLine,
            weatherIcon: icon(f.now.kind),
            imageWord: e.publicImageWord,
            lead: lead,
            week: week,
            earlier: earlier,
            edition: UpdateFeed.newsSignature(e),
            weatherOpen: Gates.isOpen(.weather, e.state, data: e.data))
    }

    private static func story(_ n: NewsItem) -> NewsStorySummary {
        let kicker: String
        switch n.tone {
        case "bad": kicker = "Warning"
        case "good": kicker = "Good news"
        default: kicker = "Report"
        }
        return NewsStorySummary(id: UpdateFeed.newsKey(n), text: n.text, kicker: kicker, tone: n.tone, dateText: GameCalendar.dateString(week: n.week))
    }

    private static func icon(_ kind: String) -> MBIcon {
        switch kind {
        case "sun": return .sun
        case "rain": return .rain
        case "snow", "cold": return .snow
        case "storm": return .storm
        default: return .cloud
        }
    }
}

struct NewsReadItem: Identifiable, Equatable {
    var id: String
    var headline: String
    var caption: String
    var detail: [String]
    var tone: String
    var isNew: Bool
}

struct PaperPageSummary: Equatable, Sendable, Identifiable {
    var id: Int
    var dateText: String
    var headline: String
    var deck: String
    var side: [String]
}

struct PaperWordSummary: Equatable, Sendable, Identifiable {
    var id: String
    var axis: String
    var word: String
}

struct NewsPaperSummary: ScreenSummary {
    var paperName: String
    var imageWord: String
    var words: [PaperWordSummary]
    var pages: [PaperPageSummary]

    static func make(_ e: GameEngine) -> NewsPaperSummary {
        NewsPaperSummary(
            paperName: e.paperName,
            imageWord: e.publicImageWord,
            words: e.publicImageWords.map { PaperWordSummary(id: $0.axis, axis: $0.axis, word: $0.word) },
            pages: e.frontPages.sorted(by: { $0.week > $1.week }).map { (p: Press.FrontPage) -> PaperPageSummary in
                PaperPageSummary(id: p.week, dateText: GameCalendar.dateString(week: p.week), headline: e.displayText(p.headline),
                                 deck: e.displayText(p.deck), side: p.side.map { e.displayText($0) })
            })
    }
}

struct NewsView: View {
    @Environment(GameStore.self) var store
    @State private var showPaper = false
    @State private var section: NewsSection = .world
    @State private var story: NewsReadItem?

    enum NewsSection: String, CaseIterable, Identifiable {
        case world, players, government, weather
        var id: String { rawValue }
        var shortTitle: String {
            switch self {
            case .world: return "World"
            case .players: return "Players"
            case .government: return "Government"
            case .weather: return "Weather"
            }
        }
    }

    var body: some View {
        if store.engine != nil, let s = store.summary("news.front", { NewsFrontSummary.make($0) }) {
            let shownSections: [NewsSection] = NewsSection.allCases.filter { (n: NewsSection) -> Bool in n != .weather || s.weatherOpen }
            VStack(spacing: MB.Space.s) {
                MBSegmented(selection: $section, items: shownSections, title: { (n: NewsSection) -> String in n.shortTitle },
                            style: .tabs, label: "News section", identifier: { (n: NewsSection) -> String in "news-section-" + n.shortTitle.lowercased() })
                    .padding(.horizontal, MB.Space.page)
                    .padding(.top, MB.Space.s)
                MBPager(items: shownSections, selection: $section) { (n: NewsSection) in
                    MBScroll {
                        switch n {
                        case .world: world(s)
                        case .players: PlayerNewsSection()
                        case .government: governmentSection
                        case .weather: WeatherSection()
                        }
                    }
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("news-app")
            .mbScreen(title: "News", accent: MBAccent.news, pinned: { PhoneTabBar() }, trailing: { EmptyView() })
            .navigationDestination(isPresented: $showPaper) { NewsPaperPage() }
            .mbSheet(item: $story, title: { (_: NewsReadItem) -> String in "Story" }, detent: .fit) { (n: NewsReadItem) in storySheet(n) }
            .onAppear { take() }
            .onChange(of: store.appRequest) { _, _ in take() }
        }
    }

    @ViewBuilder private var governmentSection: some View {
        if let e = store.engine { GovernmentNewsSection(engine: e) }
    }

    private func masthead(_ s: NewsFrontSummary) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            MBHairline()
            Text(s.paperName).mbText(.momentTitle)
            HStack(spacing: MB.Space.s) {
                Text(s.dateLine).mbText(.caption, color: MB.inkSoft)
                Spacer(minLength: MB.Space.s)
                MBIconView(s.weatherIcon, size: MB.Icon.s, color: MB.inkSoft)
                Text(s.weatherLine).mbText(.caption)
            }
            MBHairline()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("news-masthead")
    }

    @ViewBuilder private func world(_ s: NewsFrontSummary) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.gutter) {
            masthead(s)
            if let lead = s.lead {
                newsGroup(title: "Top story", items: [leadItem(lead)])
                if !s.week.isEmpty { newsGroup(title: "This week", items: s.week.map { readItem($0) }) }
                if !s.earlier.isEmpty { newsGroup(title: "Earlier", items: s.earlier.map { readItem($0) }) }
                paperLink(s)
                footer(s)
            } else {
                MBEmptyState(drawing: .emptyNews, title: "No news yet. Headlines appear as the weeks go by.", action: nil)
                    .frame(maxWidth: .infinity, minHeight: 360)
                    .padding(.top, MB.Space.xxl)
                    .accessibilityIdentifier("empty-news")
                paperLink(s)
                footer(s)
            }
        }
    }

    private func leadItem(_ lead: NewsLeadSummary) -> NewsReadItem {
        NewsReadItem(id: "lead", headline: lead.headline, caption: lead.dateline, detail: ([lead.standfirst] + lead.brief).filter { !$0.isEmpty },
                     tone: lead.isBad ? "bad" : "n", isNew: false)
    }

    private func readItem(_ n: NewsStorySummary) -> NewsReadItem {
        let cut: Range<String.Index>? = n.text.count > 60 ? n.text.range(of: ". ") : nil
        let headline: String = cut.map { String(n.text[..<$0.lowerBound]) } ?? n.text
        let rest: [String] = cut.map { [String(n.text[$0.upperBound...])] } ?? []
        return NewsReadItem(id: n.id, headline: headline, caption: n.kicker + " \u{00B7} " + n.dateText, detail: rest, tone: n.tone, isNew: store.isNew(.inbox, "n" + n.id))
    }

    private func newsGroup(title: String, items: [NewsReadItem]) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text(title).mbText(.caption, color: MB.inkFaint)
            LazyVStack(spacing: 0) {
                ForEach(Array(items.enumerated()), id: \.element.id) { (i: Int, n: NewsReadItem) in
                    if i > 0 { MBHairline() }
                    newsRow(n)
                }
            }
            .mbCard(lift: .flat)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func toneColor(_ tone: String) -> Color {
        switch tone {
        case "bad": return MB.loss
        case "good": return MB.gain
        default: return MB.inkSoft
        }
    }

    private func toneIcon(_ tone: String) -> MBIcon {
        switch tone {
        case "bad": return .warning
        case "good": return .chartUp
        default: return .newspaper
        }
    }

    private func newsRow(_ n: NewsReadItem) -> some View {
        Button { MBHaptics.play(.tick); story = n } label: {
            HStack(spacing: MB.Space.m) {
                MBIconView(toneIcon(n.tone), size: 18, color: toneColor(n.tone))
                    .frame(width: 36, height: 36)
                    .mbWell(radius: 18)
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(n.headline).mbText(.name, color: MB.ink).fixedSize(horizontal: false, vertical: true)
                    Text(n.caption).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: MB.Space.s)
                if n.isNew { MBNewDot() }
                MBIconView(.chevron, size: 14, color: MB.inkFaint)
            }
            .padding(.vertical, MB.Space.m)
            .padding(.horizontal, MB.Space.m)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
            .accessibilityElement(children: .combine)
        }
        .buttonStyle(MBRowButtonStyle())
        .accessibilityIdentifier("news-row")
    }

    private func storySheet(_ n: NewsReadItem) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            Text(n.caption).mbText(.caption, color: toneColor(n.tone))
            Text(n.headline).mbText(.cardTitle, color: MB.ink).fixedSize(horizontal: false, vertical: true)
            ForEach(Array(n.detail.enumerated()), id: \.offset) { (_: Int, line: String) in
                Text(line).mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityIdentifier("news-story")
    }

    private func paperLink(_ s: NewsFrontSummary) -> some View {
        Button { showPaper = true } label: {
            MBRow(title: "How the paper sees you", chevron: true) {
                Text(s.imageWord).mbText(.name, color: MBAccent.news.color)
            }
        }
        .buttonStyle(MBPressStyle())
        .accessibilityIdentifier("news-paper-link")
        .mbCard(lift: .flat)
    }

    private func footer(_ s: NewsFrontSummary) -> some View {
        Text("Source: the newsroom. Weather, banks, markets and the economy, and what happens to your companies.")
            .mbText(.caption)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func take() {
        if store.takeNewsPlayersRequest() { section = .players }
    }
}

struct NewsPaperPage: View {
    @Environment(GameStore.self) private var store

    var body: some View {
        if let s = store.summary("news.paper", { NewsPaperSummary.make($0) }) {
            MBScroll {
                VStack(alignment: .leading, spacing: MB.Space.s) {
                    HStack {
                        Text("How the paper sees you").mbText(.cardTitle)
                        Spacer(minLength: MB.Space.s)
                        MBStatusPill(text: s.imageWord, state: .live)
                    }
                    ForEach(s.words) { (w: PaperWordSummary) in
                        MBRow(title: w.axis) { Text(w.word).mbText(.name, color: MB.inkSoft) }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .mbCard()
                if s.pages.isEmpty {
                    MBEmptyState(drawing: .emptyNews, title: "No front page yet. The first issue is printed at the end of a week with something to report.", action: nil)
                        .frame(maxWidth: .infinity, minHeight: 360)
                        .padding(.top, MB.Space.xxl)
                        .accessibilityIdentifier("empty-news")
                } else {
                    LazyVStack(spacing: MB.Space.gutter) {
                        ForEach(s.pages) { (p: PaperPageSummary) in
                            VStack(alignment: .leading, spacing: MB.Space.s) {
                                Text(p.dateText).mbText(.caption)
                                Text(p.headline).mbText(.cardTitle).fixedSize(horizontal: false, vertical: true)
                                if !p.deck.isEmpty { Text(p.deck).mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true) }
                                ForEach(Array(p.side.enumerated()), id: \.element) { (_: Int, line: String) in
                                    Text(line).mbText(.caption).fixedSize(horizontal: false, vertical: true)
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .mbCard(lift: .flat)
                        }
                    }
                }
            }
            .mbScreen(title: s.paperName, accent: MBAccent.news, showsBack: true)
        }
    }
}
