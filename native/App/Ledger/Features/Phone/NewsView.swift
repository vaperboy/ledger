import SwiftUI
import GameCore
import Businesses
import Simulation
import Countries

struct NewsView: View {
    private var P: OutsidePalette { .news }
    @Environment(GameStore.self) var store
    @State private var showPaper = false
    @State private var section: NewsSection = .world

    var body: some View {
        if let e = store.engine {
            // The masthead and the section chips stay put; each section is a page below them that follows the finger.
            VStack(spacing: 0) {
                VStack(spacing: 0) {
                    masthead(e)
                    sectionPicker
                }
                .padding(.horizontal, 20).padding(.top, 8)
                .frame(maxWidth: 760).frame(maxWidth: .infinity)
                SegmentPager(items: shownSections, selection: $section) { (s: NewsSection) in
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 0) {
                            sectionBody(s, e)
                        }
                        .padding(.horizontal, 20).padding(.top, 4).padding(.bottom, 20)
                        .frame(maxWidth: 760).frame(maxWidth: .infinity)
                    }
                    .scrollIndicators(.hidden)
                }
            }
            .outsideScreen(P)
            .accessibilityIdentifier("news-app")
            .navigationDestination(isPresented: $showPaper) { paperPage(e) }
            .onAppear { take() }
            .onChange(of: store.appRequest) { _, _ in take() }
        }
    }

    private func masthead(_ e: GameEngine) -> some View {
        let f = e.weatherForecast(countryCode: e.state.homeCountryCode)
        let place: String = WeatherCity.name(e, e.state.homeCountryCode)
        let weather: String = WeatherText.word(f.now.kind) + ", " + WeatherText.deg(f.now.temperature) + " in " + place
        return VStack(spacing: 8) {
            HStack(spacing: 8) {
                OutsideBack()
                Text(e.paperName).textStyle(.title)
                    .lineLimit(1).minimumScaleFactor(0.5).frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityAddTraits(.isHeader)
            }
            Rectangle().fill(P.accent).frame(height: 1.5)
            HStack(spacing: 8) {
                Text(GameCalendar.dateString(week: e.state.week).uppercased()).font(.system(size: 10.5, weight: .semibold)).tracking(1.2)
                Spacer(minLength: 6)
                GlyphView(glyph: Glyph.weather(f.now.kind), size: 14, weight: 1.5, tint: P.inkSoft)
                Text(weather).font(.system(size: 11.5))
            }
            .foregroundStyle(P.inkSoft)
            Rectangle().fill(P.hairline).frame(height: 1)
        }
        .padding(.bottom, 10)
    }

    private func paperLink(_ e: GameEngine) -> some View {
        Button { showPaper = true } label: {
            HStack(spacing: 6) {
                Text("How the paper sees you:").textStyle(.caption, tint: P.inkFaint)
                Text(e.publicImageWord).textStyle(.caption, tint: P.accent, weight: .semibold)
                GlyphView(glyph: Glyph.chevron, size: 11, weight: 2, tint: P.accent)
                Spacer(minLength: 0)
            }
            .padding(.vertical, 4).contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle())
        .accessibilityIdentifier("news-paper-link")
        .padding(.bottom, 8)
    }

    private var shownSections: [NewsSection] { NewsSection.allCases.filter { (s: NewsSection) -> Bool in s != .weather || weatherOpen } }

    @ViewBuilder private func sectionBody(_ s: NewsSection, _ e: GameEngine) -> some View {
        switch s {
        case .world:
            paperLink(e)
            sourceNote("Source: the newsroom. Weather, banks, markets and the economy, and what happens to your companies.")
            frontPage(e)
        case .players:
            PlayerNewsSection(engine: e)
        case .government:
            GovernmentNewsSection(engine: e)
        case .weather:
            WeatherSection(engine: e)
        }
    }

    enum NewsSection: String, CaseIterable, Identifiable {
        case world = "World and economy", players = "Players", government = "Government", weather = "Weather"
        var id: String { rawValue }
    }

    private func take() {
        if store.takeNewsPlayersRequest() { section = .players }
    }

    private var sectionPicker: some View {
        ScrollView(.horizontal) { sectionChips }
            .scrollIndicators(.hidden)
            .padding(.bottom, 10)
    }

    private var sectionChips: some View {
        HStack(spacing: 8) {
            ForEach(shownSections) { (s: NewsSection) in
                Button { section = s } label: {
                    Text(s.rawValue).textStyle(.caption, tint: section == s ? P.accentInk : P.inkSoft, weight: .semibold)
                        .padding(.horizontal, 12).padding(.vertical, 7)
                        .background(Capsule().fill(section == s ? P.accent : Color.clear))
                        .overlay(Capsule().stroke(section == s ? Color.clear : P.lineStrong, lineWidth: 1))
                }
                .buttonStyle(PressableStyle())
                .accessibilityIdentifier("news-section-\(s.rawValue.lowercased().components(separatedBy: " ")[0])")
                .accessibilityAddTraits(section == s ? .isSelected : [])
            }
        }
    }

    private var weatherOpen: Bool {
        guard let e = store.engine else { return false }
        return Gates.isOpen(.weather, e.state, data: e.data)
    }

    private func sourceNote(_ text: String) -> some View {
        Text(text).textStyle(.caption, tint: P.inkFaint).fixedSize(horizontal: false, vertical: true).padding(.bottom, 12)
    }

    private struct Lead {
        var headline: String
        var standfirst: String
        var brief: [String]
        var dateline: String
        var skipText: String?
    }

    @ViewBuilder private func frontPage(_ e: GameEngine) -> some View {
        let news: [NewsItem] = e.news
        let thisWeek: [NewsItem] = news.filter { $0.week == e.state.week }.sorted { ($0.tone == "bad" ? 0 : 1) < ($1.tone == "bad" ? 0 : 1) }
        let older: [NewsItem] = news.filter { $0.week != e.state.week }
        if let lead = lead(e, thisWeek: thisWeek, older: older) {
            leadStory(lead)
            let shown: Set<String> = Set(([lead.skipText ?? lead.headline] + lead.brief).map { (t: String) -> String in NewsText.subject(t) })
            let rest: [NewsItem] = thisWeek.filter { (n: NewsItem) -> Bool in !shown.contains(NewsText.subject(n.text)) }
            if !rest.isEmpty { storyGrid(rest) }
            let earlier: [NewsItem] = older.filter { $0.text != lead.skipText }
            if !earlier.isEmpty { earlierList(earlier) }
        } else {
            VStack(spacing: 8) {
                Text("No news yet").textStyle(.title)
                Text("Headlines about the economy, other players and your companies appear as the weeks go by. Tap Next day on Home to move time on.")
                    .textStyle(.body, tint: P.inkSoft).multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity).padding(.vertical, 40)
        }
    }

    private func lead(_ e: GameEngine, thisWeek: [NewsItem], older: [NewsItem]) -> Lead? {
        // A daily tip is advice, so an issue led by one (printed before tips were kept off the front page) is passed over.
        if let p = e.frontPages.first(where: { (f: Press.FrontPage) -> Bool in !f.headline.hasPrefix("Tip: ") }) {
            let side: [String] = p.side.filter { (t: String) -> Bool in !t.hasPrefix("Tip: ") }.map { e.displayText($0) }
            return Lead(headline: e.displayText(p.headline.tidyMoney), standfirst: e.displayText(p.deck), brief: side,
                        dateline: "FRONT PAGE · " + GameCalendar.dateString(week: p.week).uppercased(), skipText: e.displayText(p.headline))
        }
        let plain: (NewsItem) -> Bool = { (n: NewsItem) -> Bool in !n.text.hasPrefix("Tip: ") }
        if let n = thisWeek.first(where: plain) ?? older.first(where: plain) ?? thisWeek.first ?? older.first {
            return Lead(headline: n.text, standfirst: "", brief: [], dateline: "TOP STORY · " + GameCalendar.dateString(week: n.week).uppercased(), skipText: n.text)
        }
        return nil
    }

    private func leadStory(_ l: Lead) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(l.dateline).font(.system(size: 10.5, weight: .semibold)).tracking(1.4).foregroundStyle(P.accent)
            Text(l.headline).textStyle(.display)
                .fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
            if !l.standfirst.isEmpty {
                Text(l.standfirst).font(.system(size: 15.5, design: .serif)).italic().foregroundStyle(P.inkSoft)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if !l.brief.isEmpty {
                VStack(alignment: .leading, spacing: 5) {
                    ForEach(Array(l.brief.enumerated()), id: \.offset) { _, s in
                        Text("— " + s).textStyle(.caption, tint: P.inkFaint).fixedSize(horizontal: false, vertical: true)
                    }
                }.padding(.top, 2)
            }
        }
        .padding(.bottom, 16)
    }

    private func sectionLabel(_ title: String) -> some View {
        HStack(spacing: 10) {
            Text(title.uppercased()).font(.system(size: 10.5, weight: .semibold)).tracking(1.6).foregroundStyle(P.ink)
            Rectangle().fill(P.lineStrong).frame(height: 1)
        }
        .padding(.top, 14).padding(.bottom, 10)
    }

    @ViewBuilder private func storyGrid(_ items: [NewsItem]) -> some View {
        let left: [NewsItem] = items.enumerated().filter { $0.offset % 2 == 0 }.map { $0.element }
        let right: [NewsItem] = items.enumerated().filter { $0.offset % 2 == 1 }.map { $0.element }
        sectionLabel("This week")
        HStack(alignment: .top, spacing: 0) {
            column(left).padding(.trailing, 12)
            Rectangle().fill(P.line).frame(width: 1)
            column(right).padding(.leading, 12)
        }
    }

    private func column(_ items: [NewsItem]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(items.enumerated()), id: \.offset) { i, n in
                if i > 0 { Rectangle().fill(P.hairline).frame(height: 1).padding(.vertical, 12) }
                story(n)
            }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }

    private func kicker(_ tone: String) -> (String, String, Color) {
        switch tone {
        case "bad": return ("Warning", Glyph.warning, P.loss)
        case "good": return ("Good news", Glyph.market, P.gain)
        default: return ("Report", Glyph.news, P.inkSoft)
        }
    }

    private func story(_ n: NewsItem) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            storyText(n)
        }
    }

    private func storyText(_ n: NewsItem) -> some View {
        let k = kicker(n.tone)
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 4) {
                GlyphView(glyph: k.1, size: 11, weight: 1.8, tint: k.2)
                Text(k.0.uppercased()).font(.system(size: 9.5, weight: .semibold)).tracking(1).foregroundStyle(k.2)
            }
            Text(n.text).font(.serifTitle(16)).foregroundStyle(P.ink).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .newMarker(.news, "n" + UpdateFeed.newsKey(n), style: .dot, important: n.tone == "bad", alignment: .topTrailing)
        .accessibilityElement(children: .combine)
    }

    private func earlierList(_ items: [NewsItem]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            sectionLabel("Earlier")
            ForEach(Array(items.enumerated()), id: \.offset) { i, n in
                if i > 0 { Rectangle().fill(P.hairline).frame(height: 1) }
                VStack(alignment: .leading, spacing: 2) {
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        Text(GameCalendar.dateString(week: n.week)).textStyle(.caption, tint: P.inkFaint, numeric: true).frame(width: 74, alignment: .leading)
                        Text(n.text).font(.system(size: 13.5, design: .serif)).foregroundStyle(P.inkSoft).fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                    }
                    .newMarker(.news, "n" + UpdateFeed.newsKey(n), style: .dot, important: n.tone == "bad", alignment: .topTrailing)
                    .accessibilityElement(children: .combine)
                }
                .padding(.vertical, 9)
            }
        }
    }

    private func paperPage(_ e: GameEngine) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Space.l) { paper(e) }
                .padding(.horizontal, 18).padding(.top, 4).padding(.bottom, 20)
                .frame(maxWidth: 760).frame(maxWidth: .infinity)
        }
        .scrollIndicators(.hidden)
        .ledgerBackground()
        .appScreen(title: e.paperName, subtitle: "The local business paper")
        .environment(\.outsidePalette, P)
        .preferredColorScheme(.light)
    }

    @ViewBuilder private func paper(_ e: GameEngine) -> some View {
        let pages = e.frontPages
        VStack(alignment: .leading, spacing: 4) {
            Text(e.paperName).textStyle(.title)
        }
        CardSection(title: "How the paper sees you", trailing: { Text(e.publicImageWord).textStyle(.caption, tint: P.accent) }) {
            VStack(spacing: 0) {
                ForEach(Array(e.publicImageWords.enumerated()), id: \.offset) { i, w in
                    FlatRow(label: w.axis, value: w.word, rule: i > 0)
                }
            }
        }
        if pages.isEmpty {
            NoteCard(text: "No front page yet. The first issue is printed at the end of a week with something to report.", glyph: Glyph.news)
        }
        ForEach(Array(pages.enumerated()), id: \.offset) { _, p in
            CardSection(title: GameCalendar.dateString(week: p.week), trailing: { EmptyView() }) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(e.displayText(p.headline.tidyMoney)).textStyle(.figure).fixedSize(horizontal: false, vertical: true)
                    if !p.deck.isEmpty { Text(e.displayText(p.deck)).textStyle(.body, tint: P.inkSoft).fixedSize(horizontal: false, vertical: true) }
                    ForEach(Array(p.side.enumerated()), id: \.offset) { _, s in
                        Text("· " + e.displayText(s)).textStyle(.caption, tint: P.inkFaint).fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
    }
}
