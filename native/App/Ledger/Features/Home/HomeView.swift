import SwiftUI
import GameCore
import Simulation
import Finance
import Businesses

struct HomeScreen: View {
    @Environment(GameStore.self) private var store
    @Environment(\.mbTabActive) private var tabActive
    @Environment(Entitlements.self) private var ent
    @Environment(\.mbAmbient) private var ambient
    @Environment(\.mbMotion) private var motion
    @Environment(\.scenePhase) private var scenePhase
    @ObservedObject private var streak = StreakModel.shared
    @ObservedObject private var season = SeasonModel.shared
    @State private var summary = HomeSummary.placeholder
    @State private var flashes: [Int: HomeCompanyTile.Flash] = [:]
    @State private var edge = MBScrollEdge()
    @State private var pageWidth: CGFloat = 390

    private var backgroundID: String { MBSkinCatalog.background(season.pass.equipped[SeasonReward.Kind.screenBackground.rawValue]).id }
    private var cardID: String { MBSkinCatalog.skin(season.pass.equipped[SeasonReward.Kind.bankCard.rawValue]).id }
    private var cardWidth: CGFloat { Self.cardWidth(page: pageWidth) }

    static let headerShown: Double = 1

    static func cardWidth(page: CGFloat) -> CGFloat { max(200, min(page, 560) - MB.Space.page * 2) }

    var body: some View {
        let look: PlayerLook = PlayerLook.forBackground(id: backgroundID)
        VStack(spacing: 0) {
            HomeTopBar(header: summary.header, waiting: summary.bell, openBell: { openBell() })
                .background(alignment: .top) {
                    headerFade(look)
                        .padding(.bottom, -MB.Space.xl)
                        .ignoresSafeArea(edges: .top)
                        .allowsHitTesting(false)
                        .modifier(MBScrollEdgeReveal(edge: edge, shown: Self.headerShown))
                }
                .zIndex(1)
            MBScroll(lazy: false) {
                opening(look)
                    .background(MBNoTopBounce().frame(width: 0, height: 0))
                worthCard
                if summary.isReady {
                    LookPanel(look: look) { HomePanel(summary: summary, look: look, stepsLook: PlayerLook.forBackground(id: backgroundID), flashes: flashes) }
                        .padding(.horizontal, -MB.Space.page)
                }
            }
            .mask { Rectangle().ignoresSafeArea(edges: [.bottom, .horizontal]) }
        }
        .frame(minWidth: 0, maxWidth: .infinity)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { pageWidth = $0 }
        .onPreferenceChange(MBScrolledKey.self) { (now: Bool) in
            MainActor.assumeIsolated { edge.note(now) }
        }
        .mbClearsTabBar { LookBackdrop(backgroundID: backgroundID) }
        .environment(\.mbSheetLook, look)
        .task(id: tabActive ? store.revision : -1) { if tabActive || !summary.isReady { refresh() } }
        .onChange(of: store.isDayTurning) { _, turning in if !turning { refresh() } }
        .onChange(of: store.dayTurn.gate) { _, _ in post() }
        .task(id: ready && scenePhase == .active) {
            guard ready, scenePhase == .active, !streak.openedToday else { return }
            await MBMotion.sleep(0.8)
            guard !Task.isCancelled else { return }
            let reward: LoginReward? = await streak.openToday()
            if let reward { store.tell("Daily streak", reward.text, tone: "good") }
        }
        .onAppear {
            store.ambient = ambient
            store.motion = motion
            store.premiumOpen = SeasonModel.shared.premiumClaimable(plus: ent.hasPlusPerks, founder: ent.isFounder)
        }
        .onChange(of: ent.hasPlusPerks) { _, plus in
            store.premiumOpen = SeasonModel.shared.premiumClaimable(plus: plus, founder: ent.isFounder)
        }
    }

    private func headerFade(_ look: PlayerLook) -> some View {
        let tone: Color = look.isDark ? look.solid : LookTone.scrimColour.color
        return VStack(spacing: 0) {
            tone
            LinearGradient(colors: [tone, tone.opacity(0)], startPoint: .top, endPoint: .bottom)
                .frame(height: MB.Space.xl)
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

    @ViewBuilder private func opening(_ look: PlayerLook) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xxs) {
            HomeDateLine(header: summary.header, color: .white)
            if let debt = summary.debt {
                Text(debt.title).mbText(.momentTitle, color: .white).fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                Text(debt.because).mbText(.body, color: .white).fixedSize(horizontal: false, vertical: true)
            } else if summary.isReady {
                HomeWeekHeadline(week: summary.week, look: pictureLook(look))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbPictureText()
        .padding(MB.Space.s)
        .background(RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous).fill(LookTone.scrimColour.color.opacity(0.4)))
    }

    private func pictureLook(_ look: PlayerLook) -> PlayerLook {
        var out: PlayerLook = look.isDark ? look : PlayerLook.forBackground(id: MBSkinCatalog.background(nil).id)
        out.ink = LookTone.white.color
        out.soft = LookTone.white.color
        return out
    }

    private func openBell() {
        guard let waiting = summary.waitingDecisions else {
            if summary.dayOffer != nil { store.reopenOffer() } else { store.openApp(.inbox, tab: .inbox) }
            return
        }
        if waiting.onlyJobs && summary.dayOffer == nil {
            store.openHiring()
        } else if let id = waiting.messageID, waiting.count == 1, summary.dayOffer == nil {
            store.openMessage(id)
        } else {
            store.openApp(.inbox, tab: .inbox)
        }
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
        for (i, company) in next.companies.enumerated() {
            guard let k = summary.companies.firstIndex(where: { $0.id == company.id }) else { continue }
            let delay: Double = 0.05 + Double(min(i, 5)) * 0.06
            let change: Double = company.today ?? 0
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
            summary.today = next.today
            summary.waitingDecisions = next.waitingDecisions
            summary.dayOffer = next.dayOffer
            summary.week = next.week
        }
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(0.70))
            if next != summary { withAnimation(MBMotion.enter) { summary = next } }
            flashes = [:]
        }
    }
}

private struct HomePanel: View {
    let summary: HomeSummary
    let look: PlayerLook
    let stepsLook: PlayerLook
    let flashes: [Int: HomeCompanyTile.Flash]
    @Environment(GameStore.self) private var store

    private var firstDays: Bool {
        guard summary.debt == nil else { return false }
        return summary.firstSteps?.goal != nil || (summary.isReady && summary.companies.isEmpty)
    }

    var body: some View {
        VStack(spacing: MB.Space.m) {
            if let debt = summary.debt { HomeDebtCard(summary: debt, look: look) }
            if firstDays { HomeFirstSteps(summary: summary.firstSteps, company: summary.companies.first, look: stepsLook) }
            ForEach(summary.parts) { (part: HomePart) in section(part) }
            if !firstDays, let steps = summary.firstSteps { HomeFirstSteps(summary: steps, company: summary.companies.first, look: look) }
        }
    }

    @ViewBuilder private func section(_ part: HomePart) -> some View {
        switch part {
        case .shortcuts:
            HomeShortcuts(goals: summary.goalsTile, look: look)
        case .businesses:
            businesses
        case .offer:
            HomeOfferCard()
        case .today:
            HomeTodayCard(summary: summary.today, look: look)
        case .goal:
            HomeGoalsHeading(ink: look.ink)
            if let goal = summary.goal { HomeGoalCard(summary: goal, look: look) }
        case .season:
            if !summary.parts.contains(.goal) { HomeGoalsHeading(ink: look.ink) }
            if let season = summary.season { HomeSeasonCard(summary: season, look: look) }
        }
    }

    private var businesses: some View {
        HomeCompaniesSection(rows: Array(summary.companies.prefix(HomeSummary.maxCompanies)), total: summary.companies.count,
                             canStart: summary.canStartCompany, look: look, flashes: flashes, groupName: summary.groupName, showAll: { store.push(.allCompanies) })
            .equatable()
    }
}

private struct HomeGoalsHeading: View {
    let ink: Color

    var body: some View {
        Text("Goals").mbText(.momentTitle, color: ink)
            .accessibilityAddTraits(.isHeader)
            .frame(maxWidth: .infinity, alignment: .leading)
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
