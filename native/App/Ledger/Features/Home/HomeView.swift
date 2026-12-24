import SwiftUI
import GameCore
import Simulation
import Finance
import Businesses

struct HomeScreen: View {
    @Environment(GameStore.self) private var store
    @Environment(Entitlements.self) private var ent
    @Environment(\.mbAmbient) private var ambient
    @Environment(\.mbMotion) private var motion
    @ObservedObject private var streak = StreakModel.shared
    @ObservedObject private var season = SeasonModel.shared
    @State private var summary = HomeSummary.placeholder
    @State private var flashes: [Int: HomeCompanyTile.Flash] = [:]
    @State private var showAll = false
    @State private var scrolled = false
    @State private var pageWidth: CGFloat = 390
    @State private var arranging = false
    @DayKept("home.range") private var range: HomeProfitRange = .month

    private var backgroundID: String { MBSkinCatalog.background(season.pass.equipped[SeasonReward.Kind.screenBackground.rawValue]).id }
    private var cardID: String { MBSkinCatalog.skin(season.pass.equipped[SeasonReward.Kind.bankCard.rawValue]).id }
    private var cardWidth: CGFloat { Self.cardWidth(page: pageWidth) }

    static func cardWidth(page: CGFloat) -> CGFloat { max(200, min(page, 560) - MB.Space.page * 2) }

    var body: some View {
        let look: PlayerLook = PlayerLook.forBackground(id: backgroundID)
        VStack(spacing: 0) {
            HomeTopBar(header: summary.header, unread: store.unreadCount, showsGold: store.levelOpen(.store))
                .background(alignment: .top) {
                    LookTone.scrimColour.color.opacity(scrolled ? 0.92 : 0).ignoresSafeArea(edges: .top).allowsHitTesting(false)
                        .animation(MBMotion.fade, value: scrolled)
                }
                .zIndex(1)
            MBScroll(lazy: false) {
                worthCard
                    .background(MBNoTopBounce().frame(width: 0, height: 0))
                if summary.isReady {
                    LookPanel(look: look) { panel(look) }
                        .padding(.horizontal, -MB.Space.page)
                }
            }
        }
        .frame(minWidth: 0, maxWidth: .infinity)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { pageWidth = $0 }
        .onPreferenceChange(MBScrolledKey.self) { scrolled = $0 }
        .onChange(of: store.tab) { _, _ in arranging = false }
        .mbClearsTabBar { LookBackdrop(backgroundID: backgroundID) }
        .mbSheet(isPresented: $showAll, title: "All businesses", detent: .full, bleed: true) {
            AllCompaniesList(companies: summary.companies, canStart: summary.canStartCompany, open: { (id: Int) in
                showAll = false
                store.push(.company(id))
            }, start: {
                showAll = false
                store.push(.newCompany)
            })
            .environment(store)
        }
        .environment(\.mbSheetLook, look)
        .task(id: store.revision) { refresh() }
        .onChange(of: store.isDayTurning) { _, turning in if !turning { refresh() } }
        .onChange(of: store.dayTurn.gate) { _, _ in post() }
        .task(id: ready) {
            guard ready, !streak.openedToday else { return }
            await MBMotion.sleep(0.8)
            guard !Task.isCancelled else { return }
            let reward: LoginReward? = await streak.openToday()
            if let reward { store.tell("Daily streak", reward.text, tone: "good") }
        }
        .onAppear {
            store.ambient = ambient
            store.motion = motion
            store.premiumOpen = SeasonModel.shared.premiumClaimable(plus: ent.isPlus, founder: ent.isFounder)
        }
        .onChange(of: ent.isPlus) { _, plus in
            store.premiumOpen = SeasonModel.shared.premiumClaimable(plus: plus, founder: ent.isFounder)
        }
    }

    private var worthCard: some View {
        WorthCard(cardID: cardID, summary: summary.card, width: cardWidth, openRecords: {
            MBHaptics.play(.tick)
            store.openApp(.profile, request: .stats)
        }, openBank: {
            MBHaptics.play(.tick)
            store.openApp(.bank)
        }, recordsFrame: { (frame: CGRect) in store.events.heroFrame = frame })
    }

    private func panel(_ look: PlayerLook) -> some View {
        VStack(spacing: MB.Space.s) {
            if let waiting = summary.waitingDecisions { HomeWaitingCard(summary: waiting, look: look) }
            if let debt = summary.debt { HomeDebtCard(summary: debt) }
            if let steps = summary.firstSteps {
                if let goal = steps.goal { HomeFirstGoalCard(summary: steps, line: goal) }
                if !steps.pastOpening && !steps.asksForFirstBusiness { HomeFirstStepsCard(summary: steps) }
            }
            if arranging {
                HomeArrangeArea(look: look, done: { arrange(false) }) { (part: HomePart) in section(part, look) }
            } else {
                parts(look)
            }
        }
    }

    @ViewBuilder private func parts(_ look: PlayerLook) -> some View {
        ForEach(HomeLayoutStore.shared.layout.shown) { (part: HomePart) in
            section(part, look)
                .simultaneousGesture(LongPressGesture(minimumDuration: 0.5).onEnded { (_: Bool) in arrange(true) })
        }
        if summary.companies.isEmpty && HomeLayoutStore.shared.layout.hidden.contains(.businesses) && summary.firstSteps?.asksForFirstBusiness != true { businesses(look) }
        if let steps = summary.firstSteps, steps.pastOpening { HomeFirstStepsCard(summary: steps) }
        Button("Arrange") { arrange(true) }
            .buttonStyle(MBSecondaryButtonStyle(size: .small))
            .accessibilityHint("Change the order of Home")
            .accessibilityIdentifier("home-arrange")
    }

    private func arrange(_ on: Bool) {
        MBHaptics.play(.select)
        withAnimation(MBMotion.enter) { arranging = on }
    }

    @ViewBuilder private func section(_ part: HomePart, _ look: PlayerLook) -> some View {
        switch part {
        case .shortcuts:
            HomeShortcuts(goals: summary.goalsTile, look: look)
        case .profit:
            if summary.firstSteps?.asksForFirstBusiness != true { HomeProfitCard(summary: summary.profit, look: look, range: $range) }
        case .businesses:
            if !summary.companies.isEmpty || summary.firstSteps?.asksForFirstBusiness != true { businesses(look) }
        case .offer:
            HomeOfferCard()
        }
    }

    private func businesses(_ look: PlayerLook) -> some View {
        HomeCompaniesSection(rows: Array(summary.companies.prefix(HomeSummary.maxCompanies)), total: summary.companies.count,
                             canStart: summary.canStartCompany, look: look, flashes: flashes, groupName: summary.groupName, showAll: { showAll = true })
            .equatable()
    }

    private var ready: Bool {
        summary.isReady && LaunchState.shared.phase == .done && !LaunchState.shared.menuOpen
    }

    private func refresh() {
        guard !store.isDayTurning, let e = store.engine else { return }
        NextDayFilmPool.warm(DayCover.make(e).season)
        let local: HomeLocal = HomeLocal.current(e)
        let cards: [MBEvent] = store.events.cards
        let seasonReady: Int = store.seasonRewardsReady()
        let token: Int = store.revision
        Task { @MainActor in
            let next: HomeSummary = await Task.detached(priority: .userInitiated) {
                HomeSummary.make(e, local: local, cards: cards, seasonReady: seasonReady)
            }.value
            guard token == store.revision, !store.isDayTurning, next != summary else { return }
            withAnimation(MBMotion.enter) { summary = next }
        }
    }

    private func post() {
        guard let next = store.pendingHome else { return }
        summary.header = next.header
        let old: HomeSummary = summary
        for (i, company) in next.companies.enumerated() {
            guard let k = summary.companies.firstIndex(where: { $0.id == company.id }) else { continue }
            let delay: Double = 0.05 + Double(min(i, 5)) * 0.06
            let change: Double = company.weekProfit - old.companies[k].weekProfit
            withAnimation(MBMotion.roll.delay(delay)) { summary.companies[k] = company }
            if abs(change) > 0.5 {
                let flash: HomeCompanyTile.Flash = change > 0 ? .gain : .loss
                Task { @MainActor in
                    try? await Task.sleep(for: .seconds(delay))
                    flashes[company.id] = flash
                }
            }
        }
        withAnimation(MBMotion.roll.delay(MBMotion.quick)) {
            summary.card = next.card
            summary.profit = next.profit
        }
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(0.70))
            if next != summary { withAnimation(MBMotion.enter) { summary = next } }
            flashes = [:]
        }
    }
}

extension GameEngine {
    var canStartCompany: Bool {
        let none: Bool = !state.companies.contains { (c: Company) -> Bool in c.status.isLive }
        return none || Gates.isOpen(.newCompany, state, data: data)
    }
}

extension GameStore {
    func openHiring() {
        let posts = (engine?.teamOverview().vacancies ?? []).filter { $0.companyID != nil }
        if let id = (posts.first(where: { $0.needed }) ?? posts.first)?.companyID {
            push(.companyAt(id, .staff))
        } else if let id = engine?.state.companies.first(where: { $0.status.isLive })?.id {
            push(.companyAt(id, .staff))
        }
    }
}
