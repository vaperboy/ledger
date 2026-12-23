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
    @State private var flashes: [Int: HomeCompanyRow.Flash] = [:]
    @State private var showAll = false
    @State private var scrolled = false
    @State private var headerDepth: CGFloat = 0
    @State private var range: HomeProfitRange = .month
    @State private var greeting: String = HomeTopBar.greeting(at: Date())

    private var cardSkin: MBBankCardSkin { MBSkinCatalog.skin(season.pass.equipped[SeasonReward.Kind.bankCard.rawValue]) }

    var body: some View {
        VStack(spacing: 0) {
            HomeTopBar(header: summary.header, unread: store.unreadCount, showsGold: store.levelOpen(.store), greeting: greeting)
                .equatable()
                .mbPictureText()
                .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).maxY } action: { headerDepth = $0 }
                .background(alignment: .top) {
                    MB.chromeTop.opacity(scrolled ? 1 : 0).ignoresSafeArea(edges: .top).allowsHitTesting(false)
                        .animation(MBMotion.fade, value: scrolled)
                }
                .zIndex(1)
            MBScroll(lazy: false) {
                HomeBalanceCard(summary: summary.card, skin: cardSkin).equatable().background(MBNoTopBounce().frame(width: 0, height: 0))
                if summary.isReady {
                    HomeActionRow(goals: summary.goalsTile)
                    if let steps = summary.firstSteps {
                        if let goal = steps.goal {
                            HomeFirstGoalCard(summary: steps, line: goal)
                            HomeResultSection()
                        }
                        if !steps.pastOpening && !steps.asksForFirstBusiness { HomeFirstStepsCard(summary: steps) }
                    }
                    if let debt = summary.debt { HomeDebtCard(summary: debt) }
                    if summary.firstSteps?.goal == nil { HomeProfitCard(summary: summary.profit, range: $range) }
                    if !summary.companies.isEmpty || summary.firstSteps?.asksForFirstBusiness != true {
                        HomeCompaniesSection(rows: Array(summary.companies.prefix(HomeSummary.maxCompanies)), total: summary.companies.count,
                                             canStart: summary.canStartCompany, flashes: flashes, showAll: { showAll = true })
                            .equatable()
                    }
                    if let steps = summary.firstSteps, steps.pastOpening { HomeFirstStepsCard(summary: steps) }
                    if let steps = summary.firstSteps, steps.goal != nil, !steps.asksForFirstBusiness { HomeProfitCard(summary: summary.profit, range: $range) }
                    HomeOfferCard()
                    if summary.firstSteps?.goal == nil { HomeResultSection() }
                }
            }
        }
        .onPreferenceChange(MBScrolledKey.self) { scrolled = $0 }
        .mbClearsTabBar()
        .background(EquippedBackground(textDepth: headerDepth))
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
            greeting = HomeTopBar.greeting(at: Date())
            store.ambient = ambient
            store.motion = motion
            store.premiumOpen = SeasonModel.shared.premiumClaimable(plus: ent.isPlus, founder: ent.isFounder)
        }
        .onChange(of: ent.isPlus) { _, plus in
            store.premiumOpen = SeasonModel.shared.premiumClaimable(plus: plus, founder: ent.isFounder)
        }
    }

    private var ready: Bool {
        summary.isReady && LaunchState.shared.phase == .done && !LaunchState.shared.menuOpen
    }

    private func refresh() {
        guard !store.isDayTurning, let e = store.engine else { return }
        store.dayResult.settle(on: e)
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
                let flash: HomeCompanyRow.Flash = change > 0 ? .gain : .loss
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
