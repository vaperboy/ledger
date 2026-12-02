import SwiftUI
import GameCore
import Simulation
import Finance
import Businesses

struct HomeScreen: View {
    static let bottomClearance: CGFloat = 136

    @Environment(GameStore.self) private var store
    @Environment(Entitlements.self) private var ent
    @Environment(\.mbAmbient) private var ambient
    @Environment(\.mbMotion) private var motion
    @Environment(\.mbZoomNamespace) private var zoomNS
    @ObservedObject private var streak = StreakModel.shared
    @State private var summary = HomeSummary.placeholder
    @State private var range: NetWorthCardRange = .month
    @State private var pacer = MBGridPacer()
    private let board = DecisionBoard.shared
    @State private var seasonReady: Int = 0
    @State private var flashes: [Int: CompanyCard.Flash] = [:]
    @State private var showAll = false

    var body: some View {
        ScrollViewReader { (proxy: ScrollViewProxy) in
            MBScroll {
                MBCardGrid(items: pacer.shown) { (item: MBGridItem) in cell(item).id(item.id) }
            }
            .onChange(of: HomeScrollTarget.shared.request) { _, request in
                guard let request else { return }
                let target: String? = request == "first.decision" ? summary.decisions.first.map { "decision.\($0.id)" } : request
                if let target { withAnimation(MBMotion.enter) { proxy.scrollTo(target, anchor: .top) } }
                HomeScrollTarget.shared.request = nil
            }
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            MBHeader(home: headerInfo, onProfile: { store.openProfile() }, onGold: { store.openApp(.store) })
        }
        .safeAreaInset(edge: .bottom, spacing: 0) { Color.clear.frame(height: Self.bottomClearance) }
        .background(MBGround(accent: nil))
        .mbSheet(isPresented: $showAll, title: "All companies", detent: .full, bleed: true) {
            AllCompaniesList(companies: summary.companies, canStart: summary.canStartCompany, open: { (id: Int) in
                showAll = false
                store.push(.company(id), on: .company)
            }, start: {
                showAll = false
                store.push(.newCompany, on: .company)
            })
            .environment(store)
        }
        .task(id: store.revision) { refresh() }
        .task(id: store.events.cards.map(\.id)) { refresh() }
        .onChange(of: store.isDayTurning) { _, turning in if !turning { refresh() } }
        .onChange(of: store.dayTurn.gate) { _, _ in post() }
        .task {
            guard !streak.openedToday else { return }
            let reward: LoginReward? = await streak.openToday()
            if let reward { store.tell("Daily streak", reward.text, tone: "good") }
        }
        .onAppear {
            store.ambient = ambient
            store.motion = motion
            store.premiumOpen = SeasonModel.shared.premiumOpen(plus: ent.isPlus, founder: ent.isFounder)
        }
        .onChange(of: ent.isPlus) { _, plus in
            store.premiumOpen = SeasonModel.shared.premiumOpen(plus: plus, founder: ent.isFounder)
        }
        .modifier(MorningCardHost())
    }

    private var headerInfo: MBHomeHeaderInfo {
        let h: HomeHeaderSummary = summary.header
        return MBHomeHeaderInfo(name: h.name, level: h.level, levelProgress: h.levelProgress, date: h.dateText,
                                gold: StoreSession.shared.gold, look: ProfileLocal.shared.avatar)
    }

    private func refresh() {
        guard !store.isDayTurning, let e = store.engine else { return }
        let ready: Int = store.seasonRewardsReady()
        let next: HomeSummary = HomeSummary.make(e, cards: store.events.cards, seasonReady: ready)
        seasonReady = ready
        guard next != summary else { return }
        let before: Set<String> = Set(summary.grid.map(\.id))
        let arrived: Bool = next.grid.contains { (i: MBGridItem) -> Bool in
            !before.contains(i.id) && (i.id.hasPrefix("decision.") || i.id.hasPrefix("event."))
        }
        let first: Bool = summary == .placeholder
        withAnimation(MBMotion.enter) { summary = next }
        pacer.propose(next.grid)
        if arrived && !first {
            MBHaptics.play(.cardLand)
            MBSound.play(.toast)
        }
    }

    private func post() {
        guard let next = store.pendingHome else { return }
        let old: HomeSummary = summary
        for (i, company) in next.companies.enumerated() {
            guard let k = summary.companies.firstIndex(where: { $0.id == company.id }) else { continue }
            let delay: Double = 0.05 + Double(min(i, 5)) * 0.06
            let change: Double = company.weekProfit - old.companies[k].weekProfit
            withAnimation(MBMotion.roll.delay(delay)) { summary.companies[k] = company }
            if abs(change) > 0.5 {
                let flash: CompanyCard.Flash = change > 0 ? .gain : .loss
                Task { @MainActor in
                    try? await Task.sleep(for: .seconds(delay))
                    flashes[company.id] = flash
                }
            }
        }
        withAnimation(MBMotion.roll.delay(0.1)) {
            summary.netWorth = next.netWorth
            summary.week = next.week
        }
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(0.70))
            board.clearResolved()
            var merged: HomeSummary = next
            let newest: [MBEvent] = Array(store.events.cards.reversed())
            merged.events = Array(newest.prefix(HomeSummary.maxEvents))
            merged.moreEvents = max(0, newest.count - merged.events.count)
            merged.grid = merged.makeGrid()
            withAnimation(MBMotion.enter) { summary = merged }
            pacer.propose(merged.grid)
            flashes = [:]
        }
    }

    @ViewBuilder private func cell(_ item: MBGridItem) -> some View {
        let id: String = item.id
        if id == "networth" {
            NetWorthBankCard(summary: summary.netWorth)
        } else if id == "networth.chart" {
            NetWorthChartCard(summary: summary.netWorth, range: $range)
        } else if id == "week" {
            WeekCard(summary: summary.week, currencyCode: summary.netWorth.currencyCode)
        } else if id == "rewards", let rewards = summary.rewards {
            HomeRewardsCard(count: rewards.count, onlySeason: seasonReady > 0 && seasonReady == rewards.count)
        } else if id == "decisions.more" {
            StripCard(title: "\(summary.moreDecisions) more \(summary.moreDecisions == 1 ? "decision" : "decisions")", icon: .flag) {
                store.openApp(.inbox)
            }
        } else if id == "events.more" {
            StripCard(title: "\(summary.moreEvents) more \(summary.moreEvents == 1 ? "update" : "updates")", icon: .chevron) {
                store.openApp(.inbox)
            }
        } else if id == "companies.all" {
            StripCard(title: "All companies (\(summary.companies.count))", icon: .factory) { showAll = true }
                .accessibilityIdentifier("show-all-companies")
        } else if id == "firstWeek", let firstWeek = summary.firstWeek {
            FirstWeekGoalCard(goal: firstWeek).equatable()
        } else if id == "goal", let goal = summary.goal {
            HomeGoalCard(next: goal)
        } else if id == "start" {
            StartCompanyCard()
        } else if id.hasPrefix("decision."), let d = summary.decisions.first(where: { "decision.\($0.id)" == id }) {
            HomeDecisionCard(summary: d, board: board, currencyCode: summary.netWorth.currencyCode)
        } else if id.hasPrefix("event."), let ev = summary.events.first(where: { "event.\($0.id)" == id }) {
            MBEventCard(event: ev, onOpen: { if let link = ev.link { store.push(link) } }, onDismiss: { store.events.dismissCard(ev.id) })
        } else if id.hasPrefix("company."), let c = summary.companies.first(where: { "company.\($0.id)" == id }) {
            CompanyCard(summary: c, wide: item.kind == .wide, first: summary.companies.first?.id == c.id, flash: flashes[c.id])
        } else {
            Color.clear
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
        let posts = (engine?.teamOverview().vacancies ?? []).filter { $0.companyID != nil && $0.scope != "chain" }
        if let id = (posts.first(where: { $0.needed }) ?? posts.first)?.companyID {
            push(.companyAt(id, .staff))
        } else if let id = engine?.state.companies.first(where: { $0.status.isLive })?.id {
            push(.companyAt(id, .staff))
        }
    }
}
