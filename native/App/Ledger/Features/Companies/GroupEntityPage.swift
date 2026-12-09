import SwiftUI
import GameCore
import Countries
import Businesses
import Simulation
import Events

struct EntityOverviewSummary: ScreenSummary {
    var profit: Double
    var revenue: Double
    var staff: Int
    var brand: Double
    var isOpen: Bool
    var openText: String
    var franchised: Int
    var waiting: Int
    var currency: Currency
    var hero: MBTradeHeroSummary?

    @MainActor static func make(_ e: GameEngine, entity: GroupEntity) -> EntityOverviewSummary {
        let cos: [Company] = entity.members.compactMap { (id: Int) -> Company? in e.state.company(id) }.filter { (c: Company) -> Bool in c.status.isLive }
        var staff: Int = 0
        var open: Int = 0
        var franchised: Int = 0
        var revenue: Double = 0
        var profit: Double = 0
        for c in cos {
            staff += e.state.staff(of: c).count + (c.managerID != nil ? 1 : 0)
            if c.status == .open { open += 1 }
            if e.isFranchisor(companyID: c.id) { franchised += e.franchiseSystem(companyID: c.id)["units"].array.count }
            let f = e.financeOverview(companyID: c.id)
            revenue += f.monthRevenue
            profit += f.monthProfit
        }
        let openText: String = entity.isChain ? "\(open) of \(cos.count)" : (open > 0 ? "Open" : "Closed")
        let waiting: Int = e.boardKey(companyID: entity.companyID).map { (k: String) -> Int in e.boardOpenDecisions(key: k) } ?? 0
        return EntityOverviewSummary(profit: profit, revenue: revenue, staff: staff, brand: e.brandValue(companyID: entity.companyID), isOpen: open > 0,
                                     openText: openText, franchised: franchised, waiting: waiting, currency: e.homeCurrency,
                                     hero: entity.isChain ? nil : MBTradeHeroSummary.company(e, companyID: entity.companyID))
    }
}

struct GroupEntityPage: View {
    @Environment(GameStore.self) var store
    var entity: GroupEntity
    @Binding var section: GroupSection
    @Binding var grow: Bool

    var body: some View {
        let sum: EntityOverviewSummary? = store.summary("entityOverview." + entity.id) { (e: GameEngine) -> EntityOverviewSummary in
            EntityOverviewSummary.make(e, entity: entity)
        }
        VStack(spacing: MB.Space.s) {
            if let e = store.engine, let sum {
                MBSegmented(selection: $section, items: GroupSection.allCases, title: { (s: GroupSection) -> String in s == .board && sum.waiting > 0 ? "\(s.rawValue) \u{00B7} \(sum.waiting)" : s.rawValue }, style: .tabs,
                            label: "Company sections", identifier: { (s: GroupSection) -> String in "group-tab-" + s.rawValue })
                    .padding(.horizontal, MB.Space.page)
                    .padding(.top, MB.Space.s)
                MBPager(items: GroupSection.allCases, selection: $section) { (s: GroupSection) in
                    MBScroll { content(e, s, sum) }
                }
            }
        }
        .mbScreen(title: entity.name, subtitle: entity.kind, showsBack: true)
    }

    @ViewBuilder private func hero(_ sum: EntityOverviewSummary) -> some View {
        if let h = sum.hero {
            MBTradeHero(summary: h)
        } else if let chainID = entity.chainID {
            VStack(spacing: MB.Space.m) {
                MBHeroFigure(label: "Chain value", amount: entity.value, currency: sum.currency,
                             delta: entity.hasChange ? entity.changeAmount : nil, deltaCaption: "in 30 days")
                ChainNetworkCard(chainID: chainID)
                Button { MBHaptics.play(.tick); store.push(.chain(chainID)) } label: {
                    MBRow(title: "Open the chain", subtitle: "Locations, rules and suppliers", chevron: true,
                          leading: { MBIconView(.store, size: 20, color: MB.brass) })
                }
                .buttonStyle(MBRowButtonStyle())
                .accessibilityIdentifier("group-open-chain")
            }
            .padding(MB.Space.l)
            .frame(maxWidth: .infinity, alignment: .leading)
            .mbCard()
        }
    }

    @ViewBuilder private func content(_ e: GameEngine, _ s: GroupSection, _ sum: EntityOverviewSummary) -> some View {
        switch s {
        case .overview:
            VStack(alignment: .leading, spacing: MB.Space.gutter) {
                hero(sum)
                GroupEntityOverview(summary: sum, entity: entity)
                GroupEntityActions(entity: entity, grow: $grow)
                GroupEntityManagement(engine: e, entity: entity)
            }
        case .board: GroupBoardroom(engine: e, entity: entity)
        case .money:
            VStack(alignment: .leading, spacing: MB.Space.gutter) {
                GroupEntityMoney(engine: e, entity: entity)
                VStack(alignment: .leading, spacing: MB.Space.m) {
                    Text("Owners and sales").mbText(.cardTitle, color: MB.inkBright)
                    GroupEntityOwnership(engine: e, entity: entity)
                }
            }
        }
    }
}

struct GroupEntityOverview: View {
    var summary: EntityOverviewSummary
    var entity: GroupEntity

    private var items: [MBGridItem] {
        ["profit", "revenue", "staff", "brand", "open", "franchised"].enumerated().map { (n: Int, id: String) -> MBGridItem in
            MBGridItem(id: id, span: .half, kind: .half, priority: 100 - n)
        }
    }

    var body: some View {
        MBCardGrid(items: items) { (item: MBGridItem) in tile(item.id) }
    }

    @ViewBuilder private func tile(_ id: String) -> some View {
        switch id {
        case "profit": fact("Profit this month") { MBMoney(amount: summary.profit, currency: summary.currency, role: .cardFigure, kind: .change) }
        case "revenue": fact("Revenue this month") { MBMoney(amount: summary.revenue, currency: summary.currency, role: .cardFigure) }
        case "staff": fact("Staff") { Text("\(summary.staff)").mbText(.cardFigure, color: MB.inkBright) }
        case "brand":
            fact("Brand") {
                MBRingGauge(value: min(max(summary.brand / 100, 0), 1), label: "Brand \(Int(summary.brand.rounded())) of 100", tone: .brass, size: .s44,
                            centre: "\(Int(summary.brand.rounded()))")
                    .mbGaugeSettle(summary.brand)
            }
        case "open": fact(entity.isChain ? "Stores open" : "Open") { MBStatusPill(text: summary.openText, state: summary.isOpen ? .ok : .closed) }
        default: fact("Franchised out") { Text("\(summary.franchised)").mbText(.cardFigure, color: MB.inkBright) }
        }
    }

    private func fact<V: View>(_ label: String, @ViewBuilder _ value: () -> V) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text(label).mbText(.caption, color: MB.inkSoft)
            value().lineLimit(1).minimumScaleFactor(0.7)
        }
        .padding(MB.Space.m)
        .frame(maxWidth: .infinity, minHeight: 84, alignment: .leading)
        .mbCard()
        .accessibilityElement(children: .combine)
    }
}

struct GroupEntityActions: View {
    @Environment(GameStore.self) var store
    var entity: GroupEntity
    @Binding var grow: Bool

    var body: some View {
        HStack(spacing: MB.Space.s) {
            Button("Grow") { MBHaptics.play(.tick); grow = true }
                .buttonStyle(MBPrimaryButtonStyle(size: .regular))
                .accessibilityIdentifier("group-grow")
            Button("Open company") { MBHaptics.play(.tick); store.openCompany(entity.companyID) }
                .buttonStyle(MBSecondaryButtonStyle(size: .regular))
                .accessibilityIdentifier("group-open-company")
            Spacer(minLength: 0)
        }
    }
}

struct GroupGrowScreen: View {
    var entity: GroupEntity

    var body: some View {
        MBScroll { EntityExpansionView(companyID: entity.companyID) }
            .mbScreen(title: "Grow", subtitle: entity.name, showsBack: true)
    }
}

extension MBTradeHeroSummary {
    static func company(_ e: GameEngine, companyID: Int) -> MBTradeHeroSummary? {
        guard let co = e.state.company(companyID) else { return nil }
        let page: CompanyHeaderSummary = CompanyPageSummary.make(e, companyID: companyID).header
        let gauge = e.tradeGauge(companyID: companyID)
        let fraction: Double = gauge?.fraction ?? 0
        let hasData: Bool = gauge?.hasData ?? false
        let carTrade: Bool = co.type == "cardealer" || co.type == "usedcar"
        let tone: MBRingGauge.Tone
        if gauge?.status == .atCapacity || (gauge?.family == .retail && !carTrade && fraction < 0.25) {
            tone = .caution
        } else if gauge?.status == .open && hasData && fraction == 0 {
            tone = .loss
        } else {
            tone = .brass
        }
        return MBTradeHeroSummary(
            companyID: companyID, routeKey: page.routeKey, name: co.name, kindLine: e.tradeName(co) + " \u{00B7} " + e.cityName(co),
            picture: page.picture, crest: page.crest, status: page.status, statusText: page.statusText, lightsOff: page.lightsOff,
            worth: CompanySale.estimatedValue(e.state, companyID: companyID, data: e.data),
            currencyCode: e.currency(for: co).country.currencyCode,
            gaugeLabel: gauge?.label ?? "", gaugeFraction: fraction, gaugeCentre: gauge?.centre ?? "", gaugeCaption: gauge?.caption ?? "",
            gaugeTone: tone, hasGaugeData: hasData)
    }
}
