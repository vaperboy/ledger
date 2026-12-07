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
    @State private var summary = HomeSummary.placeholder
    @State private var flashes: [Int: HomeCompanyRow.Flash] = [:]
    @State private var showAll = false

    var body: some View {
        VStack(spacing: 0) {
            MBHeader(home: headerInfo, onProfile: { store.openProfile() }, onGold: { store.openStore() })
                .zIndex(1)
            MBScroll(lazy: false) {
                MBCardGrid(items: summary.items(hasResult: store.dayResult.hasResult)) { (item: MBGridItem) in cell(item) }
            }
        }
        .background(MBGround(accent: nil))
        .mbSheet(isPresented: $showAll, title: "All companies", detent: .full, bleed: true) {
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
            store.ambient = ambient
            store.motion = motion
            store.premiumOpen = SeasonModel.shared.premiumClaimable(plus: ent.isPlus, founder: ent.isFounder)
        }
        .onChange(of: ent.isPlus) { _, plus in
            store.premiumOpen = SeasonModel.shared.premiumClaimable(plus: plus, founder: ent.isFounder)
        }
    }

    private var ready: Bool {
        !summary.header.dateText.isEmpty && LaunchState.shared.phase == .done
    }

    private var headerInfo: MBHomeHeaderInfo {
        let h: HomeHeaderSummary = summary.header
        return MBHomeHeaderInfo(name: h.name, level: h.level, levelProgress: h.levelProgress, date: h.dateText,
                                gold: StoreSession.shared.gold, look: ProfileLocal.shared.avatar,
                                opensProfile: true, showsGold: store.levelOpen(.store),
                                cash: h.dateText.isEmpty ? "" : store.money(h.cash),
                                cashChange: h.cashChange.map { (d: Double) -> MBHeadlineChange in .against(d, { (v: Double) -> String in store.short(v) }, since: "yesterday") })
    }

    private func refresh() {
        guard !store.isDayTurning, let e = store.engine else { return }
        store.dayResult.settle(on: e)
        let next: HomeSummary = HomeSummary.make(e, cards: store.events.cards, seasonReady: store.seasonRewardsReady())
        guard next != summary else { return }
        withAnimation(MBMotion.enter) { summary = next }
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
                let flash: HomeCompanyRow.Flash = change > 0 ? .gain : .loss
                Task { @MainActor in
                    try? await Task.sleep(for: .seconds(delay))
                    flashes[company.id] = flash
                }
            }
        }
        withAnimation(MBMotion.roll.delay(0.1)) {
            summary.netWorth = next.netWorth
        }
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(0.70))
            withAnimation(MBMotion.enter) { summary = next }
            flashes = [:]
        }
    }

    @ViewBuilder private func cell(_ item: MBGridItem) -> some View {
        switch item.id {
        case "networth":
            NetWorthBankCard(summary: summary.netWorth, goals: summary.goalsTile).equatable()
        case "companies":
            if summary.companies.isEmpty {
                StartCompanyCard()
            } else {
                HomeCompaniesBox(rows: Array(summary.companies.prefix(HomeSummary.maxCompanies)), total: summary.companies.count,
                                 flashes: flashes, showAll: { showAll = true })
                    .equatable()
            }
        case "today":
            DayResultCard(player: store.dayResult, onAnswer: { (take: Bool) in store.settleDayOffer(take: take) })
        case "decision":
            HomeDecisionSlot()
        default:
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
