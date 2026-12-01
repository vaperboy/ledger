import SwiftUI
import UniformTypeIdentifiers
import GameCore
import Countries
import SaveSystem
import Businesses
import Simulation
import Finance

struct StartView: View {
    @Environment(GameStore.self) var store
    @Environment(AdCoordinator.self) private var ads
    @State private var summary: SaveSummary?
    @State private var pending: PendingAction?
    @State private var settingUp = false
    @State private var showSettings = false
    @ScaledMetric(relativeTo: .largeTitle) private var heroSize: CGFloat = 44
    private let countries: [Country] = (try? CountryBook.bundled().countries) ?? []

    private var hasSave: Bool { !TestHooks.shared.firstLaunch && store.hasSavedGame }

    private var replacedLine: String {
        if let s = summary { return "\(s.playerName)'s game (week \(s.week + 1), \(s.companies) \(s.companies == 1 ? "company" : "companies")) will be replaced." }
        return "The saved game that could not be opened will be replaced."
    }

    private func replacingSave(_ title: String, button: String, _ body: @escaping () -> Void) {
        guard hasSave else { body(); return }
        pending = PendingAction(title: title, message: replacedLine + " The copy before it is kept as a backup file, but the game will no longer open it.",
                                button: button, alwaysAsk: true, tone: .warning, icon: "arrow.counterclockwise", run: body)
    }

    private func begin(country: String, trade: String, company: String, player: String, channel: SalesChannel) {
        replacingSave("Start a new game?", button: "Start new game") {
            store.newGame(name: player, countryCode: country, story: .fresh, tradeID: trade, companyName: company, channel: channel)
            ads.resetForNewSave()
        }
    }

    var body: some View {
        Group {
            if settingUp {
                NewPlayerSetup(onClose: { settingUp = false }, begin: { (country: String, trade: String, company: String, player: String, channel: SalesChannel) in begin(country: country, trade: trade, company: company, player: player, channel: channel) })
            } else {
                home
            }
        }
        .ledgerBackground()
        .onAppear { summary = store.currentSaveSummary() }
        .mbConfirm($pending)
        .mbSheet(isPresented: $showSettings, title: "Settings", detent: .full) { SettingsView(embedded: true) }
    }

    private var home: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Space.xxl) {
                HStack {
                    Spacer()
                    Button { MBHaptics.play(.tick); showSettings = true } label: {
                        GlyphView(glyph: Glyph.settings, size: 22)
                            .frame(width: 44, height: 44).contentShape(Rectangle())
                    }
                    .buttonStyle(PressableStyle())
                    .accessibilityLabel("Settings")
                }
                VStack(alignment: .leading, spacing: Theme.Space.s) {
                    Text("Ledger").font(.serifTitle(heroSize)).foregroundStyle(Theme.ink)
                        .accessibilityAddTraits(.isHeader)
                    Text("A business tycoon game, played one day at a time.").textStyle(.body, tint: Theme.inkSoft)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.top, Theme.Space.xl)
                if let problem = store.loadProblem {
                    problemCard(problem)
                } else if hasSave {
                    saveSummary
                } else if StartPictures.ready {
                    StartPictures()
                } else {
                    promises
                }
            }
            .padding(.horizontal, Theme.Space.page).padding(.bottom, Theme.Space.xl)
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
        }
        .scrollIndicators(.hidden)
        .safeAreaInset(edge: .bottom, spacing: 0) { primaryButtons }
    }

    private var primaryButtons: some View {
        VStack(spacing: Theme.Space.xs) {
            if hasSave && store.loadProblem == nil {
                Button("Continue") { MBHaptics.play(.tick); store.loadCurrent() }
                    .buttonStyle(PrimaryButtonStyle(fullWidth: true))
                    .accessibilityIdentifier("start-continue")
                Button("New game") { MBHaptics.play(.tick); settingUp = true }
                    .buttonStyle(TertiaryButtonStyle(fullWidth: true, tint: Theme.inkSoft))
                    .accessibilityIdentifier("start-new")
            } else {
                Button("Start") { MBHaptics.play(.tick); settingUp = true }
                    .buttonStyle(PrimaryButtonStyle(fullWidth: true))
                    .accessibilityIdentifier("start-new")
            }
        }
        .padding(.horizontal, Theme.Space.page).padding(.top, Theme.Space.m).padding(.bottom, Theme.Space.s)
        .frame(maxWidth: 560)
        .frame(maxWidth: .infinity)
        .background(Theme.page)
    }

    private var promises: some View {
        let items: [(glyph: String, title: String, line: String)] = [
            (Glyph.group, "Open a business", ""),
            (Glyph.reports, "Keep the books", ""),
            (Glyph.invest, "Top the rich list", ""),
        ]
        return VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(items.enumerated()), id: \.offset) { (i: Int, it: (glyph: String, title: String, line: String)) in
                if i > 0 { Hairline().padding(.leading, Theme.Icon.medium + Theme.Space.m) }
                LedgerRow(leading: .glyph(it.glyph), leadingTint: Theme.ink, title: it.title, subtitle: it.line, lineLimit: 3)
                    .padding(.vertical, Theme.Space.xs)
            }
        }
        .padding(.top, Theme.Space.xl)
    }

    private var saveSummary: some View {
        VStack(alignment: .leading, spacing: Theme.Space.m) {
            Text("Your game").textStyle(.label, tint: Theme.inkFaint)
            if let s = summary {
                let country = countries.first { $0.code == s.countryCode }
                VStack(alignment: .leading, spacing: Theme.Space.xxs) {
                    Text(s.playerName).textStyle(.title).lineLimit(1).minimumScaleFactor(0.7)
                    Text("\(country.map { "\($0.flag) \($0.name)" } ?? s.countryCode) · \(GameCalendar.dateString(week: s.week))")
                        .textStyle(.caption)
                }
                FigureRow(items: [
                    .init(label: "Week", value: "\(s.week + 1)"),
                    .init(label: "Companies", value: "\(s.companies)"),
                    .init(label: "Saved", value: s.savedAt.formatted(.relative(presentation: .named))),
                ], columns: 3)
                .padding(.top, Theme.Space.m)
                .overlay(alignment: .top) { Hairline() }
            } else {
                Text("A saved game is waiting.").textStyle(.body, tint: Theme.inkSoft)
            }
        }
    }

    private func problemCard(_ problem: String) -> some View {
        VStack(alignment: .leading, spacing: Theme.Space.s) {
            HStack(spacing: Theme.Space.s) {
                LedgerGlyph(glyph: Glyph.warning, size: Theme.Icon.medium, tint: Theme.warn)
                Text("Your save could not be opened").textStyle(.headline)
            }
            Text(problem).textStyle(.body).fixedSize(horizontal: false, vertical: true)
            Button("Try again") { MBHaptics.play(.tick); store.loadCurrent(); summary = store.currentSaveSummary() }
                .buttonStyle(TertiaryButtonStyle(size: .compact))
                .padding(.leading, -Theme.Space.s)
        }
        .padding(Theme.Space.l)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: Theme.Radius.medium, style: .continuous).fill(Theme.surfaceRaised))
    }
}

/// The first-launch pictures (onboarding.1 to onboarding.4), swiped through, each with its line at the bottom.
struct StartPictures: View {
    static let pages: [(art: String, title: String)] = [
        ("onboarding.1", "Open a business"),
        ("onboarding.2", "Hire your people"),
        ("onboarding.3", "Grow it, keep the books"),
        ("onboarding.4", "Top the rich list"),
    ]

    static var ready: Bool { pages.allSatisfy { ArtAsset.exists($0.art) } }

    @State private var page = 0

    var body: some View {
        TabView(selection: $page) {
            ForEach(Array(Self.pages.enumerated()), id: \.offset) { (i: Int, p: (art: String, title: String)) in
                picture(p.art)
                    .overlay(alignment: .bottom) {
                        LinearGradient(colors: [.clear, Color.black.opacity(0.75)], startPoint: .top, endPoint: .bottom)
                            .frame(height: 140)
                    }
                    .overlay(alignment: .bottomLeading) {
                        Text(p.title).font(.title2.weight(.bold)).foregroundStyle(.white)
                            .padding(.horizontal, Theme.Space.l).padding(.bottom, Theme.Space.xl + Theme.Space.s)
                    }
                    .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.hero, style: .continuous))
                    .padding(.horizontal, 2)
                    .tag(i)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(p.title)
            }
        }
        .tabViewStyle(.page(indexDisplayMode: .always))
        .aspectRatio(1170.0 / 1600.0, contentMode: .fit)
        .frame(maxWidth: 420)
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder private func picture(_ name: String) -> some View {
        #if canImport(UIKit)
        ArtLoaded(source: ArtAsset.source(name), size: CGSize(width: 430, height: 430)) { phase in
            switch phase {
            case .image(let img): img.resizable().scaledToFill()
            case .loading: Color.clear.overlay { ArtPlaceholder(shape: .rounded(0)) }
            case .missing: EmptyView()
            }
        }
        #endif
    }
}
