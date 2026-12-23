import SwiftUI
import GameCore
import Countries
import Businesses
import Simulation

struct CountriesSummary: ScreenSummary {
    var mine: [MarketUI.CountryLine]
    var groups: [Group]
    var countries: Int
    var sites: Int
    var homeName: String

    struct Group: Equatable, Sendable, Identifiable {
        var id: String
        var lines: [MarketUI.CountryLine]
    }

    static func make(_ e: GameEngine) -> CountriesSummary {
        let all: [MarketUI.CountryLine] = MarketData.countries(e)
        let mine: [MarketUI.CountryLine] = all.filter { (c: MarketUI.CountryLine) -> Bool in c.yourCompanies > 0 || c.isHome }
        let rest: [MarketUI.CountryLine] = all.filter { (c: MarketUI.CountryLine) -> Bool in c.yourCompanies == 0 && !c.isHome }
        let regions: [String] = Array(Set(rest.map { (c: MarketUI.CountryLine) -> String in c.region })).sorted()
        let groups: [Group] = regions.map { (r: String) -> Group in
            Group(id: r, lines: rest.filter { (c: MarketUI.CountryLine) -> Bool in c.region == r })
        }
        let sites: Int = mine.reduce(0) { (a: Int, c: MarketUI.CountryLine) -> Int in a + c.yourCompanies }
        let abroad: Int = mine.filter { (c: MarketUI.CountryLine) -> Bool in !c.isHome && c.yourCompanies > 0 }.count
        return CountriesSummary(mine: mine, groups: groups, countries: abroad == 0 ? 0 : abroad + 1, sites: sites, homeName: e.homeCountry.name)
    }
}

struct WorldCountriesPage: View {
    @Environment(GameStore.self) var store
    var open: (MarketRoute) -> Void

    var body: some View {
        if let s = store.summary("world.countries", { CountriesSummary.make($0) }) {
            MBScroll {
                reach(s)
                Text("Your countries").mbText(.cardTitle, color: MB.ink).frame(maxWidth: .infinity, alignment: .leading)
                countryCard(s.mine)
                ForEach(s.groups) { (g: CountriesSummary.Group) in
                    Text(g.id).mbText(.cardTitle, color: MB.ink).frame(maxWidth: .infinity, alignment: .leading)
                    countryCard(g.lines)
                }
            }
            .accessibilityIdentifier("world-countries")
        }
    }

    private func reach(_ s: CountriesSummary) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text("Your reach").mbText(.cardTitle, color: MB.ink)
            if s.countries == 0 {
                Text("Home only").mbText(.bigFigure, color: MB.inkBright)
            } else {
                MBRollingFigure(value: Double(s.countries), format: { (v: Double) -> String in
                    "\(Int(v))" + (s.countries == 1 ? " country" : " countries")
                })
            }
            if s.sites > 0 {
                Text("\(s.sites.countText("company", plural: "companies")) \u{00B7} home \(s.homeName)").mbText(.caption, color: MB.inkSoft)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("world-countries-hero")
    }

    private func countryCard(_ list: [MarketUI.CountryLine]) -> some View {
        LazyVStack(spacing: 0) {
            ForEach(list) { (c: MarketUI.CountryLine) in
                countryRow(c)
            }
        }
        .mbCard()
    }

    private func countryRow(_ c: MarketUI.CountryLine) -> some View {
        let pop: String = c.population >= 10 ? String(format: "%.0f m", c.population) : String(format: "%.1f m", c.population)
        let tax: String = "tax " + Figures.percent(c.profitTax, decimals: 0)
        let value: String = c.yourCompanies > 0 ? c.yourCompanies.countText("company", plural: "companies") : (c.isHome ? "Home" : "")
        return Button { open(.country(c.id)) } label: {
            MBRow(title: c.name + (c.isHome && c.yourCompanies > 0 ? " \u{00B7} home" : ""),
                  subtitle: "\(pop) people \u{00B7} \(c.currency) \u{00B7} \(tax)") {
                Text(c.flag).mbText(.cardFigure, color: MB.ink)
                    .frame(width: 36, height: 36)
                    .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(MB.well))
            } trailing: {
                VStack(alignment: .trailing, spacing: MB.Space.xxs) {
                    if !value.isEmpty { Text(value).mbText(.caption, color: MB.ink) }
                    Text(MarketWords.level(c.demand) + " demand").mbText(.caption, color: MB.inkSoft)
                }
            }
        }
        .buttonStyle(MBRowButtonStyle())
        .accessibilityIdentifier("world-country-\(c.id)")
    }
}

struct WorldPeoplePage: View {
    var body: some View {
        WorldAroundView()
            .accessibilityIdentifier("world-people")
    }
}

enum MarketWords {
    static func level(_ v: Double) -> String { v >= 1.15 ? "Strong" : (v >= 0.85 ? "Average" : "Weak") }
    static func cost(_ v: Double) -> String { v >= 1.15 ? "High" : (v >= 0.85 ? "Average" : "Low") }
}

struct CountryPageSummary: ScreenSummary {
    struct Here: Equatable, Sendable, Identifiable {
        var id: Int
        var name: String
        var type: String
        var subtitle: String
        var isOpen: Bool
    }

    struct Expander: Equatable, Sendable, Identifiable {
        var id: Int
        var title: String
    }

    struct City: Equatable, Sendable, Identifiable {
        var id: String
        var name: String
        var subtitle: String
        var value: String
    }

    var known: Bool
    var name: String
    var region: String
    var flag: String
    var population: String
    var currency: String
    var figures: [Figure]
    var here: [Here]
    var cities: [City]
    var expanders: [Expander]
    var isHome: Bool

    struct Figure: Equatable, Sendable, Identifiable {
        var label: String
        var value: String
        var id: String { label }
    }

    static func make(_ e: GameEngine, code: String) -> CountryPageSummary {
        guard let c = e.data.countries[code] else {
            return CountryPageSummary(known: false, name: "", region: "", flag: "", population: "", currency: "", figures: [], here: [], cities: [],
                                      expanders: [], isHome: false)
        }
        let live: [Company] = e.state.companies.filter { (co: Company) -> Bool in co.status.isLive && co.countryCode == code }
        let here: [Here] = live.map { (co: Company) -> Here in
            Here(id: co.id, name: co.name, type: co.type, subtitle: "\(e.tradeName(co)) \u{00B7} \(e.cityName(co))", isOpen: co.status == .open)
        }
        let trade: String? = live.first { (co: Company) -> Bool in co.status == .open }?.type ?? MarketData.companies(e).first?.type
        let cities: [City] = MarketData.cities(e, country: code, tradeID: trade).prefix(12).map { (city: MarketCity) -> City in
            City(id: city.id, name: city.name,
                 subtitle: "\(Int(saturating: city.population.rounded()).formatted())k \u{00B7} \(MarketWords.level(city.tradeDemand ?? city.demand)) demand \u{00B7} \(MarketWords.cost(city.rentLevel)) rent",
                 value: city.yourCompanies > 0 ? city.yourCompanies.countText("company", plural: "companies") : "")
        }
        let expanders: [Expander] = MarketData.expanders(e, country: code).map { (co: Company) -> Expander in
            Expander(id: co.id, title: "\(co.name) \u{00B7} \(e.tradeName(co))")
        }
        let pop: String = c.populationMillions >= 10 ? String(format: "%.0f million", c.populationMillions) : String(format: "%.1f million", c.populationMillions)
        let figures: [Figure] = [
            Figure(label: "Demand", value: MarketWords.level(c.marketStrength)),
            Figure(label: "Wages", value: MarketWords.cost(c.wageLevel)),
            Figure(label: "Rents", value: MarketWords.cost(c.rentLevel)),
            Figure(label: "Tax on profit", value: Figures.percent(c.profitTax, decimals: 0)),
            Figure(label: "Dividend tax", value: Figures.percent(c.dividendTax, decimals: 0)),
            Figure(label: "Employer costs", value: Figures.percent(c.employerSocial, decimals: 0)),
        ]
        return CountryPageSummary(known: true, name: c.name, region: c.region, flag: c.flag, population: pop, currency: c.currencyCode, figures: figures,
                                  here: here, cities: cities, expanders: expanders, isHome: code == e.state.homeCountryCode)
    }
}

private struct FlagEntrance: ViewModifier {
    @Environment(\.mbMotion) private var motion
    @State private var shown = false

    func body(content: Content) -> some View {
        content
            .opacity(shown ? 1 : 0)
            .offset(y: shown || motion.reduceMotion ? 0 : 24)
            .scaleEffect(shown || motion.reduceMotion ? 1 : 0.96)
            .onAppear { withAnimation(MBMotion.enter) { shown = true } }
    }
}

struct CountryPage: View {
    @Environment(GameStore.self) var store
    var countryCode: String
    @State private var abroadFor: Int?
    @State private var next: MarketRoute?
    @State private var choosing = false

    var body: some View {
        Group {
            if let s = store.summary("world.country." + countryCode, { CountryPageSummary.make($0, code: countryCode) }), s.known {
                MBScroll {
                    hero(s)
                    figures(s)
                    yours(s)
                    cities(s)
                }
                .safeAreaInset(edge: .bottom, spacing: 0) {
                    openAction(s)
                        .padding(.horizontal, MB.Space.page)
                        .padding(.vertical, MB.Space.s)
                }
                .mbScreen(title: s.name, subtitle: s.region, accent: MBAccent.civic)
                .navigationDestination(item: $abroadFor) { (id: Int) in AbroadOptionsView(companyID: id, country: countryCode) }
                .navigationDestination(item: $next) { (r: MarketRoute) in MarketDestination(route: r) }
                .mbSheet(isPresented: $choosing, title: "Open a company here", detent: .fit) {
                    VStack(spacing: 0) {
                        ForEach(s.expanders) { (x: CountryPageSummary.Expander) in
                            Button {
                                MBHaptics.play(.tick)
                                choosing = false
                                abroadFor = x.id
                            } label: {
                                MBRow(title: x.title, chevron: true)
                            }
                            .buttonStyle(MBRowButtonStyle())
                        }
                    }
                }
            } else {
                MBEmptyState.nothingFound(title: "Unknown country")
                    .mbScreen(title: "Country", subtitle: "World \u{00B7} Countries", accent: MBAccent.civic)
            }
        }
    }

    private func hero(_ s: CountryPageSummary) -> some View {
        HStack(spacing: MB.Space.l) {
            Text(s.flag).font(MBFont.fixed(size: 40, weight: 400))
                .frame(width: 78, height: 78)
                .background(RoundedRectangle(cornerRadius: 39, style: .continuous).fill(MB.well))
                .modifier(FlagEntrance())
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: MB.Space.xs) {
                Text("Your companies here").mbText(.cardTitle, color: MB.ink)
                if s.here.isEmpty {
                    Text("None yet").mbText(.bigFigure, color: MB.inkBright)
                } else {
                    Text("\(s.here.count)").mbText(.bigFigure, color: MB.inkBright)
                }
                Text("\(s.population) people \u{00B7} \(s.currency)").mbText(.caption, color: MB.inkSoft)
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("world-country-hero")
    }

    private func figures(_ s: CountryPageSummary) -> some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: MB.Space.s), count: 3), spacing: MB.Space.s) {
            ForEach(s.figures) { (f: CountryPageSummary.Figure) in
                VStack(spacing: MB.Space.xs) {
                    Text(f.value).mbText(.rowFigure, color: MB.inkBright).lineLimit(1).minimumScaleFactor(0.7)
                    Text(f.label).mbText(.caption, color: MB.inkSoft)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, MB.Space.m)
                .mbWell()
                .accessibilityElement(children: .combine)
            }
        }
    }

    @ViewBuilder private func yours(_ s: CountryPageSummary) -> some View {
        if !s.here.isEmpty {
            VStack(alignment: .leading, spacing: MB.Space.s) {
                Text("Yours here").mbText(.cardTitle, color: MB.ink)
                LazyVStack(spacing: 0) {
                    ForEach(s.here) { (h: CountryPageSummary.Here) in
                        let row = MBRow(title: h.name, subtitle: h.subtitle) {
                            MBArt(.file("trade." + h.type)).frame(width: 36, height: 36).clipShape(RoundedRectangle(cornerRadius: MB.Radius.well))
                        }
                        if h.isOpen {
                            Button { next = .company(h.id) } label: { row }
                                .buttonStyle(MBRowButtonStyle())
                                .accessibilityIdentifier("world-country-company-\(h.id)")
                        } else {
                            row.accessibilityIdentifier("world-country-company-\(h.id)")
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .mbCard()
        }
    }

    private func cities(_ s: CountryPageSummary) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text("Cities").mbText(.cardTitle, color: MB.ink)
            LazyVStack(spacing: 0) {
                ForEach(s.cities) { (c: CountryPageSummary.City) in
                    MBRow(title: c.name, subtitle: c.subtitle) {
                        Text(c.value).mbText(.caption, color: MB.inkSoft)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
    }

    @ViewBuilder private func openAction(_ s: CountryPageSummary) -> some View {
        VStack(spacing: MB.Space.xs) {
            if s.isHome {
                Button("Open a company here") { store.push(.newCompany) }
                    .buttonStyle(MBPrimaryButtonStyle(size: .large))
                    .accessibilityIdentifier("world-country-open-company")
            } else if s.expanders.count > 1 {
                Button("Open a company here") { choosing = true }
                    .buttonStyle(MBPrimaryButtonStyle(size: .large))
                    .accessibilityIdentifier("world-country-open-company")
            } else if let only = s.expanders.first {
                Button("Open a company here") { abroadFor = only.id }
                    .buttonStyle(MBPrimaryButtonStyle(size: .large))
                    .accessibilityIdentifier("world-country-open-company")
            } else {
                Button("Open a company here") {}
                    .buttonStyle(MBPrimaryButtonStyle(size: .large))
                    .disabled(true)
                    .accessibilityHint("No company of yours can start here yet")
                    .accessibilityIdentifier("world-country-open-company")
                Text("No company of yours can start here yet").mbText(.caption, color: MB.inkFaint)
            }
        }
    }
}

struct WorldPeopleSummary: ScreenSummary {
    static let favourThreshold = 64.0

    struct Person: Equatable, Sendable, Identifiable {
        var id: String
        var name: String
        var line: String
        var word: String
        var canAsk: Bool
    }

    struct Favour: Equatable, Sendable, Identifiable {
        var id: Int
        var name: String
        var line: String
        var kind: WorldAround.FavourKind
    }

    struct Owned: Equatable, Sendable, Identifiable {
        var id: Int
        var name: String
        var line: String
        var value: Double
        var depth: Int
    }

    struct Place: Equatable, Sendable, Identifiable {
        var id: String
        var title: String
        var cities: [Row]
    }

    struct Row: Equatable, Sendable, Identifiable {
        var id: String
        var title: String
        var detail: String
    }

    var label: String
    var text: String
    var opens: String
    var risks: String
    var groups: [WorldAround.ImageGroup]
    var people: [Person]
    var favours: [Favour]
    var owned: [Owned]
    var places: [Place]
    var inner: [String]
    var allies: [String]
    var others: [String]

    static func make(_ e: GameEngine) -> WorldPeopleSummary {
        var copy = e
        let contacts: [WorldAround.Contact] = copy.peopleYouKnow()
        let infl: WorldAround.Influence = copy.mapInfluence()
        let img: WorldAround.Image = e.worldImage()
        let people: [Person] = contacts.map { (c: WorldAround.Contact) -> Person in
            Person(id: c.id, name: c.name, line: c.role.rawValue + " \u{00B7} " + c.organisation, word: c.word, canAsk: c.relationship >= favourThreshold)
        }
        let favours: [Favour] = e.favours().filter { (f: WorldAround.Favour) -> Bool in f.status == .open }.map { (f: WorldAround.Favour) -> Favour in
            let prefix: String = f.kind == .owed ? "Owes you: " : f.kind == .promise ? "You promised: " : "You owe them: "
            return Favour(id: f.id, name: f.name, line: prefix + f.text, kind: f.kind)
        }
        let owned: [Owned] = e.mapOwnership().map { (n: WorldAround.OwnershipNode) -> Owned in
            Owned(id: n.id, name: n.name,
                  line: n.trade + (n.ownership < 100 ? " \u{00B7} you own \(Figures.percentPoints(n.ownership, decimals: 0))" : ""), value: n.value, depth: n.depth)
        }
        let places: [Place] = e.mapPresence().map { (p: WorldAround.CountryPresence) -> Place in
            let cities: [Row] = p.cities.filter { (c: WorldAround.CityTile) -> Bool in c.companies > 0 }.map { (c: WorldAround.CityTile) -> Row in
                Row(id: c.id, title: c.name, detail: "\(c.companies) \u{00B7} " + c.trades.joined(separator: ", "))
            }
            return Place(id: p.id, title: p.flag + " " + p.name, cities: cities)
        }
        return WorldPeopleSummary(label: img.label, text: img.text, opens: img.opens, risks: img.risks, groups: img.groups, people: people,
                                  favours: favours, owned: owned, places: places, inner: infl.inner, allies: infl.allies, others: infl.others)
    }
}

extension WorldAround.ImageGroup: @unchecked Sendable {}
extension WorldAround.FavourKind: Sendable {}

struct WorldAroundView: View {
    @Environment(GameStore.self) var store

    private func report(_ r: WorldAround.ActionResult?) {
        switch r {
        case .ok(let msg)?:
            MBHaptics.play(.outcomeGood)
            store.show(msg, tone: "good")
        case .refused(let why)?:
            MBHaptics.play(.refuse)
            store.show(why, tone: "warn")
        case nil: store.show("No game is open.", tone: "warn")
        }
    }

    var body: some View {
        if let s = store.summary("world.people", { WorldPeopleSummary.make($0) }) {
            MBScroll {
                seenAs(s)
                people(s)
                if !s.favours.isEmpty { favours(s) }
                owned(s)
                places(s)
                circles(s)
            }
        }
    }

    private func card<Content: View>(_ title: String, tint: Color = MB.ink, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text(title).mbText(.cardTitle, color: tint)
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
    }

    private func pillState(_ word: String) -> MBStatusPill.State {
        switch word {
        case "Trusted", "Close": return .ok
        case "Friendly", "Acquaintance": return .closed
        default: return .tight
        }
    }

    private func seenAs(_ s: WorldPeopleSummary) -> some View {
        card("Seen as", tint: MBAccent.civic.color) {
            Text(s.label).mbText(.name, color: MB.ink)
            Text(s.text).mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            Text("Opens: " + s.opens).mbText(.caption, color: MB.inkFaint)
            Text("Risks: " + s.risks).mbText(.caption, color: MB.inkFaint)
            LazyVStack(spacing: 0) {
                ForEach(s.groups) { (g: WorldAround.ImageGroup) in
                    MBRow(title: g.name) { Text(g.word).mbText(.caption, color: MB.inkSoft) }
                }
            }
        }
    }

    private func people(_ s: WorldPeopleSummary) -> some View {
        card("People you know") {
            if s.people.isEmpty {
                MBEmptyState(drawing: .team, title: "You know nobody in business yet. Open a company and people will find you.")
            } else {
                LazyVStack(spacing: 0) {
                    ForEach(s.people) { (p: WorldPeopleSummary.Person) in
                        MBRow(title: p.name, subtitle: p.line) {
                            MBIconView(.person, size: 18, color: MB.inkSoft)
                                .frame(width: 36, height: 36)
                                .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(MB.well))
                        } trailing: {
                            VStack(alignment: .trailing, spacing: MB.Space.xs) {
                                MBStatusPill(text: p.word, state: pillState(p.word))
                                if p.canAsk {
                                    Button("Ask a favour") {
                                        report(store.act { $0.askForFavour(contactID: p.id) })
                                    }
                                    .buttonStyle(MBSecondaryButtonStyle(size: .small))
                                    .accessibilityLabel("Ask \(p.name) for a favour")
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    private func favours(_ s: WorldPeopleSummary) -> some View {
        card("Favours and promises") {
            LazyVStack(spacing: 0) {
                ForEach(s.favours) { (f: WorldPeopleSummary.Favour) in
                    MBRow(title: f.name, subtitle: f.line) {
                        if f.kind != .owe {
                            Button(f.kind == .owed ? "Call in" : "Keep it") {
                                let calling: Bool = f.kind == .owed
                                withAnimation(MBMotion.exit) {
                                    report(store.act { calling ? $0.callInFavour(favourID: f.id) : $0.keepPromise(favourID: f.id) })
                                }
                            }
                            .buttonStyle(MBSecondaryButtonStyle(size: .small))
                            .accessibilityLabel((f.kind == .owed ? "Call in the favour from " : "Keep your promise to ") + f.name)
                        }
                    }
                    .transition(.opacity.combined(with: .offset(y: 24)))
                }
            }
        }
    }

    private func owned(_ s: WorldPeopleSummary) -> some View {
        card("What you own") {
            if s.owned.isEmpty {
                Text("You own no companies yet.").mbText(.body, color: MB.inkSoft)
            } else {
                LazyVStack(spacing: 0) {
                    ForEach(s.owned) { (n: WorldPeopleSummary.Owned) in
                        MBRow(title: n.name, subtitle: n.line) {
                            Text(store.compact(n.value)).mbText(.rowFigure, color: MB.inkBright).monospacedDigit()
                        }
                        .padding(.leading, CGFloat(max(0, n.depth - 1)) * MB.Space.l)
                    }
                }
            }
        }
    }

    private func places(_ s: WorldPeopleSummary) -> some View {
        card("Where you are") {
            if s.places.isEmpty {
                Text("No companies yet.").mbText(.body, color: MB.inkSoft)
            } else {
                LazyVStack(spacing: 0) {
                    ForEach(s.places) { (p: WorldPeopleSummary.Place) in
                        MBRow(title: p.title)
                        ForEach(p.cities) { (c: WorldPeopleSummary.Row) in
                            MBRow(title: c.title) { Text(c.detail).mbText(.caption, color: MB.inkSoft) }
                                .padding(.leading, MB.Space.l)
                        }
                    }
                }
            }
        }
    }

    private func circles(_ s: WorldPeopleSummary) -> some View {
        card("Circles of influence") {
            LazyVStack(spacing: 0) {
                circle("Inside", s.inner)
                circle("Allies", s.allies)
                circle("The wary", s.others)
            }
        }
    }

    private func circle(_ title: String, _ names: [String]) -> some View {
        let text: String = names.isEmpty ? "None yet" : names.prefix(3).joined(separator: ", ") + (names.count > 3 ? " +\(names.count - 3)" : "")
        return MBRow(title: title) {
            Text(text).mbText(.caption, color: MB.inkSoft).multilineTextAlignment(.trailing)
        }
    }
}
