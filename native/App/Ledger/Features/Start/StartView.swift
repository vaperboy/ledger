import SwiftUI
import GameCore
import Countries
import SaveSystem
import Businesses
import Simulation
import Finance

struct StartView: View {
    private enum Phase { case title, terms, founder }

    private static let countryBook: [Country] = (try? CountryBook.bundled().countries) ?? []

    @Environment(GameStore.self) var store
    @Environment(AdCoordinator.self) private var ads
    @Environment(\.mbMotion) private var motion
    @State private var phase: Phase = .title
    @State private var summary: SaveSummary?
    @State private var currency: Currency?
    @State private var pending: PendingAction?
    @State private var showSettings = false
    @State private var continueAfterTerms = false
    @State private var markDrawn: CGFloat = 0
    @State private var revealed = false

    private var replacedLine: String {
        if let s = summary { return "\(s.playerName)'s game (week \(s.week + 1), \(s.companies) \(s.companies == 1 ? "company" : "companies")) will be replaced." }
        return "The saved game that could not be opened will be replaced."
    }

    private var phaseTransition: AnyTransition {
        motion.reduceMotion
            ? .opacity
            : .asymmetric(insertion: .opacity.combined(with: .offset(y: 24)).combined(with: .scale(scale: 0.96)), removal: .opacity)
    }

    private func go(_ next: Phase) {
        withAnimation(motion.reduceMotion ? MBMotion.fade : MBMotion.enter) { phase = next }
    }

    private func startNew() {
        go(Terms.accepted ? .founder : .terms)
    }

    private func begin(country: String, trade: String, company: String, player: String, channel: SalesChannel) {
        Task { _ = await store.newGame(name: player, countryCode: country, story: .fresh, tradeID: trade, companyName: company, channel: channel); ads.resetForNewSave() }
    }

    private func refreshSummary() {
        let s = store.currentSaveSummary()
        summary = s
        currency = s.flatMap { sum in
            Self.countryBook.first { $0.code == sum.countryCode }.map { Currency(country: $0, rates: ExchangeRates()) }
        }
    }

    var body: some View {
        ZStack {
            switch phase {
            case .title:
                titleBody.transition(phaseTransition)
            case .terms:
                TermsView(onAccept: {
                    let resume = continueAfterTerms
                    continueAfterTerms = false
                    go(resume ? .title : .founder)
                    if resume { Task { await store.loadCurrent() } }
                })
                .transition(phaseTransition)
            case .founder:
                NewPlayerSetup(onClose: { go(.title) }, begin: { (country: String, trade: String, company: String, player: String, channel: SalesChannel) in
                    begin(country: country, trade: trade, company: company, player: player, channel: channel)
                })
                .ledgerBackground()
                .transition(phaseTransition)
            }
        }
        .task { refreshSummary() }
        .mbConfirm($pending)
        .mbSheet(isPresented: $showSettings, title: "Settings", detent: .full) { SettingsView(embedded: true) }
    }

    private var titleBody: some View {
        GeometryReader { geo in
            ZStack {
                MB.groundDeep.ignoresSafeArea()
                MBGoldDust(layer: .far, running: MBAmbient.shared.isRunning)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                MBGoldDust(layer: .front, running: MBAmbient.shared.isRunning)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)

                VStack(spacing: MB.Space.m) {
                    LedgerIcon(svg: MBGlyph.ledgerMark)
                        .trim(from: 0, to: markDrawn)
                        .stroke(MB.brassHi, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                        .frame(width: 96, height: 96)
                        .accessibilityHidden(true)
                    Text("Ledger").mbText(.momentTitle, color: MB.ink)
                        .accessibilityAddTraits(.isHeader)
                        .cardIn(shown: revealed)
                    Text("A business tycoon game, played one day at a time.")
                        .mbText(.body, color: MB.inkSoft)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, MB.Space.xl)
                        .cardIn(shown: revealed, delay: 0.06)
                }
                .position(x: geo.size.width / 2, y: geo.size.height * MarkPosition.centreY + 48 + MB.Space.m)

                VStack {
                    HStack {
                        Spacer()
                        MBRoundButton(icon: .settings, label: "Settings") { showSettings = true }
                    }
                    Spacer()
                    bottom
                }
                .padding(.horizontal, MB.Space.page)
                .padding(.bottom, MB.Space.xxl)
            }
        }
        .task { await arrive() }
    }

    @ViewBuilder private var bottom: some View {
        VStack(spacing: MB.Space.s) {
            if let problem = store.loadProblem {
                MBEmptyState(drawing: .error, title: "Your save could not be opened. " + problem, actionTitle: "Try again", action: {
                    Task { await store.loadCurrent(); refreshSummary() }
                })
                newGameButton
            } else if store.hasSavedGame {
                careerCard
                Button("Continue") {
                    if Terms.accepted {
                        Task { await store.loadCurrent() }
                    } else {
                        continueAfterTerms = true
                        go(.terms)
                    }
                }
                .buttonStyle(MBPrimaryButtonStyle(size: .large))
                .accessibilityIdentifier("start-continue")
                newGameButton
            } else {
                Button("Start") { startNew() }
                    .buttonStyle(MBPrimaryButtonStyle(size: .large))
                    .accessibilityIdentifier("start-new")
            }
        }
        .cardIn(shown: revealed, delay: 0.12)
    }

    private var newGameButton: some View {
        Button("New game") {
            pending = PendingAction(
                title: "Start a new game?",
                message: replacedLine + " The copy before it is kept as a backup file, but the game will no longer open it.",
                button: "Start new game", alwaysAsk: true, run: { startNew() })
        }
        .buttonStyle(MBSecondaryButtonStyle(size: .regular))
        .accessibilityIdentifier("start-new")
    }

    @ViewBuilder private var careerCard: some View {
        if let s = summary {
            let trend = s.trend ?? []
            VStack(alignment: .leading, spacing: MB.Space.xs) {
                Text(s.playerName).mbText(.name, color: MB.ink).lineLimit(1)
                if let company = s.companyName {
                    Text(company).mbText(.caption, color: MB.inkSoft).lineLimit(1)
                }
                HStack {
                    if let currency {
                        MBMoney(amount: s.netWorth, currency: currency, role: .cardFigure, kind: .amount)
                    }
                    Spacer(minLength: MB.Space.m)
                    if trend.count >= 2, let first = trend.first, let last = trend.last {
                        MBSparkline(points: trend, tone: last > first ? .gain : last < first ? .loss : .neutral)
                            .frame(width: 64, height: 30)
                    }
                }
                Text("Week \(s.week + 1) · Day \((s.day ?? 0) + 1) · saved \(s.savedAt.formatted(.relative(presentation: .named)))")
                    .mbText(.caption, color: MB.inkSoft)
            }
            .padding(MB.Space.l)
            .frame(maxWidth: .infinity, alignment: .leading)
            .mbCard()
            .accessibilityElement(children: .combine)
        }
    }

    private func arrive() async {
        let cold = LaunchState.shared.arrivalPending
        if cold || motion.reduceMotion {
            markDrawn = 1
        } else {
            withAnimation(.easeOut(duration: 0.55)) { markDrawn = 1 }
        }
        let wait: UInt64 = cold ? 700_000_000 : (motion.reduceMotion ? 0 : 650_000_000)
        try? await Task.sleep(nanoseconds: wait)
        if Task.isCancelled { return }
        revealed = true
    }
}
