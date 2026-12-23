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
            let f = e.businessResults(companyID: c.id)
            revenue += f?.month.sales ?? 0
            profit += f?.month.estimatedProfit ?? 0
        }
        let openText: String = open > 0 ? "Open" : "Closed"
        let waiting: Int = e.boardKey(companyID: entity.companyID).map { (k: String) -> Int in e.boardOpenDecisions(key: k) } ?? 0
        return EntityOverviewSummary(profit: profit, revenue: revenue, staff: staff, isOpen: open > 0,
                                     openText: openText, franchised: franchised, waiting: waiting, currency: e.homeCurrency,
                                     hero: MBTradeHeroSummary.company(e, companyID: entity.companyID))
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
        if let h = sum.hero { MBTradeHero(summary: h) }
    }

    @ViewBuilder private func content(_ e: GameEngine, _ s: GroupSection, _ sum: EntityOverviewSummary) -> some View {
        switch s {
        case .overview:
            VStack(alignment: .leading, spacing: MB.Space.gutter) {
                hero(sum)
                GroupEntityShares(engine: e, entity: entity, waiting: sum.waiting, vote: { withAnimation(MBMotion.enter) { section = .board } })
                GroupEntityOverview(summary: sum, entity: entity)
                BusinessLocationsSection(companyID: entity.companyID)
                GroupEntityActions(entity: entity, grow: $grow)
                GroupEntityManagement(engine: e, entity: entity)
            }
        case .board: GroupBoardroom(engine: e, entity: entity)
        case .owners:
            VStack(alignment: .leading, spacing: MB.Space.gutter) {
                GroupEntityOwners(engine: e, entity: entity)
                VStack(alignment: .leading, spacing: MB.Space.m) {
                    Text("Owners and sales").mbText(.cardTitle, color: MB.inkBright)
                    GroupEntityOwnership(engine: e, entity: entity)
                }
            }
        }
    }
}

struct GroupEntityShares: View {
    var engine: GameEngine
    var entity: GroupEntity
    var waiting: Int
    var vote: () -> Void

    private var parts: [OwnerPart] {
        guard let co = engine.state.company(entity.companyID) else { return [] }
        var out: [OwnerPart] = [OwnerPart(id: "you", name: "You", percent: co.ownership)]
        for h in engine.owners(companyID: co.id).sorted(by: { $0.pct > $1.pct }) {
            out.append(OwnerPart(id: h.name, name: h.name, percent: h.pct))
        }
        return out
    }

    var body: some View {
        let owners: [OwnerPart] = parts
        let mine: Double = owners.first?.percent ?? 100
        let currency: Currency = engine.homeCurrency
        let accent: Color = LookTone.of(PlayerLook.equippedBackgroundID()).isDark ? PlayerLook.forBackground(id: PlayerLook.equippedBackgroundID()).accent : MB.brass
        VStack(alignment: .leading, spacing: MB.Space.m) {
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                Text("Company value").mbText(.caption, color: MB.inkSoft)
                Text(currency.amount(entity.value)).mbText(.dashFigure, color: MB.ink).lineLimit(1).minimumScaleFactor(0.5)
                Text("Your part: " + currency.amount(entity.value * mine / 100)).mbText(.body, color: MB.inkSoft)
            }
            .accessibilityElement(children: .combine)
            OwnerSquares(parts: owners, accent: accent)
            if waiting > 0 {
                Button {
                    MBHaptics.play(.tick)
                    vote()
                } label: {
                    Text("\(waiting) \(waiting == 1 ? "vote waits" : "votes wait") for you").frame(maxWidth: .infinity)
                }
                .buttonStyle(MBPrimaryButtonStyle(size: .regular))
                .accessibilityIdentifier("group-vote")
            }
        }
        .padding(MB.Space.l)
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
    }
}

struct GroupEntityOverview: View {
    var summary: EntityOverviewSummary
    var entity: GroupEntity

    private var halfCards: [MBGridItem] {
        ["profit", "revenue"].enumerated().map { (n: Int, id: String) -> MBGridItem in
            MBGridItem(id: id, span: .half, kind: .half, priority: 100 - n)
        }
    }

    private var infoRows: [MBFigureItem] {
        [MBFigureItem(label: "Staff", value: "\(summary.staff)"),
         MBFigureItem(label: "Open", value: summary.openText, tint: summary.isOpen ? MB.gain : MB.inkSoft),
         MBFigureItem(label: "Franchised out", value: "\(summary.franchised)")]
    }

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.gutter) {
            MBCardGrid(items: halfCards) { (item: MBGridItem) in tile(item.id) }
            MBFigureList(rows: infoRows, identifier: "entity-info")
        }
    }

    @ViewBuilder private func tile(_ id: String) -> some View {
        switch id {
        case "profit": fact("Estimated profit this month") { MBMoney(amount: summary.profit, currency: summary.currency, role: .cardFigure, kind: .change) }
        default: fact("Sales this month") { MBMoney(amount: summary.revenue, currency: summary.currency, role: .cardFigure) }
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
