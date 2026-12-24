import SwiftUI
import GameCore
import Businesses
import Simulation
import Countries

enum GroupPage: Hashable, Identifiable {
    case people, work, brand, structure, results
    case more([Int])

    var id: Self { self }
}

struct GroupHomeSummary: ScreenSummary {
    struct Waiting: Equatable, Sendable, Identifiable {
        var entity: GroupEntity
        var count: Int
        var id: String { entity.id }
    }

    var waiting: [Waiting]
    var totalWaiting: Int
    var trend: [Double]
    var profit: Double
    var staff: Int
    var companies: Int
    var offers: Int
    var jobs: Int
    var change: HistoryChange?

    @MainActor static func make(_ e: GameEngine, list: [GroupEntity], team: TeamOverview? = nil) -> GroupHomeSummary {
        var waiting: [Waiting] = []
        var total: Int = 0
        for g in list {
            guard let key = e.boardKey(companyID: g.companyID) else { continue }
            let n: Int = e.boardOpenDecisions(key: key)
            if n > 0 { waiting.append(Waiting(entity: g, count: n)); total += n }
        }
        let hist: DayHistory = e.dayHistory
        let ov: TeamOverview = team ?? e.teamOverview()
        let staff: Int = ov.companies.reduce(0) { (a: Int, l: TeamOverview.CompanyLine) -> Int in a + l.staff }
        let profit: Double = list.reduce(0) { (a: Double, g: GroupEntity) -> Double in a + g.profit }
        let offers: Int = GroupDealsSummary.make(e, memberIDs: list.map { (g: GroupEntity) -> Int in g.companyID }).asks.count
        return GroupHomeSummary(waiting: waiting, totalWaiting: total, trend: Array(hist.companies.suffix(30)),
                                profit: profit, staff: staff, companies: list.count, offers: offers,
                                jobs: ProjectBoardRows.active(e).count, change: e.companiesChange(days: 30))
    }
}

struct GroupHome: View {
    @Environment(GameStore.self) var store
    var engine: GameEngine
    var onAdd: () -> Void
    var onPick: (GroupEntity, GroupSection) -> Void
    var onPage: (GroupPage) -> Void
    @State private var spread = false

    var body: some View {
        let list: [GroupEntity] = GroupEntities.cached(store) ?? GroupEntities.build(engine)
        let sum: GroupHomeSummary? = store.summary("groupHome") { (e: GameEngine) -> GroupHomeSummary in GroupHomeSummary.make(e, list: list, team: store.teamOverviewNow) }
        let background: String = PlayerLook.equippedBackgroundID()
        let look: PlayerLook = PlayerLook.forBackground(id: background)
        VStack(spacing: 0) {
            header(sum)
                .id("group-top")
            MBScroll(lazy: false) {
                LookPanel(look: look) { panel(list, sum, look) }
                    .padding(.horizontal, -MB.Space.page)
            }
        }
        .mbClearsTabBar { LookBackdrop(backgroundID: background) }
        .environment(\.mbSheetLook, look)
    }

    private func header(_ sum: GroupHomeSummary?) -> some View {
        let currency: Currency = engine.homeCurrency
        let change: HistoryChange? = sum?.change
        let changeText: String = change.map { (c: HistoryChange) -> String in
            ChangeWords.line(currency.compact(abs(c.amount)), amount: c.amount, days: c.days)
        } ?? ""
        return HStack(alignment: .bottom, spacing: MB.Space.m) {
            VStack(alignment: .leading, spacing: 0) {
                GroupNameButton(name: engine.groupName)
                VStack(alignment: .leading, spacing: 0) {
                    Text(currency.amount(engine.netWorth.companies))
                        .mbText(.dashFigure, color: .white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                    if !changeText.isEmpty { Text(changeText).mbText(.caption, color: .white).fixedSize(horizontal: false, vertical: true) }
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("group-value")
            }
            .mbPictureText()
            Spacer(minLength: MB.Space.s)
            Button {
                MBHaptics.play(.tick)
                onAdd()
            } label: {
                MBIconView(.plus, size: MB.Icon.l, color: PlayerLook.current(store).buttonInk)
                    .frame(width: MB.Space.touch, height: MB.Space.touch)
                    .background(Circle().fill(PlayerLook.current(store).button))
                    .contentShape(Circle())
            }
            .buttonStyle(MBScalePressStyle(scale: 0.94))
            .accessibilityLabel("Add to group")
            .accessibilityIdentifier("group-add")
        }
        .padding(.horizontal, MB.Space.page)
        .padding(.top, MB.Space.xs)
        .padding(.bottom, MB.Space.s)
    }

    private func panel(_ list: [GroupEntity], _ sum: GroupHomeSummary?, _ look: PlayerLook) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            if !list.isEmpty {
                GroupTreemap(blocks: blocks(list, LookTone.of(PlayerLook.equippedBackgroundID()).blocks),
                             open: { (b: GroupBlock) in if let g = list.first(where: { $0.id == b.entityID }) { onPick(g, .overview) } },
                             openRest: { (ids: [Int]) in onPage(.more(ids)) })
                    .coachAnchor(.groupCard)
                Text("The bigger the block, the more it is worth").mbText(.caption, color: look.soft)
            }
            if list.count < 2 {
                MBEmptyState(drawing: .emptyGroup, title: "One company so far. Found or buy another and it joins your group here.",
                             actionTitle: "Add to group", action: onAdd)
                    .mbCard()
                    .accessibilityIdentifier("empty-group")
            }
            if let sum {
                decisions(sum, look)
                rows(sum, look)
            }
            PartnerSharesSection(part: .decisions)
        }
    }

    private func blocks(_ list: [GroupEntity], _ palette: [LookRGB]) -> [GroupBlock] {
        let currency: Currency = engine.homeCurrency
        let byAge: [GroupEntity] = list.sorted { (a: GroupEntity, b: GroupEntity) -> Bool in a.companyID < b.companyID }
        let wanted: [LookRGB] = byAge.indices.map { (n: Int) -> LookRGB in
            palette.isEmpty ? TradeTint.pale(0x8A93A0) : palette[n % palette.count]
        }
        let tints: [LookRGB] = BlockTint.assign(wanted)
        var tintByID: [Int: LookRGB] = [:]
        for (n, g) in byAge.enumerated() { tintByID[g.companyID] = tints[n] }
        return list.map { (g: GroupEntity) -> GroupBlock in
            let style: (theme: String, badge: String) = engine.companyStyle(companyID: g.companyID)
            let tradeID: String = engine.state.company(g.companyID)?.type ?? ""
            let own: LookRGB? = style.theme.isEmpty ? nil : TradeTint.tone(tradeID, hue: style.theme)
            return GroupBlock(id: g.companyID, entityID: g.id, name: g.name, tradeID: tradeID,
                       hue: style.theme, mark: style.badge, logoID: engine.companyLogoID(companyID: g.companyID),
                       backdropID: engine.companyBackdrop(companyID: g.companyID),
                       tint: own ?? tintByID[g.companyID] ?? TradeTint.pale(0x8A93A0),
                       value: g.value, valueText: currency.compact(g.value), profit: g.profit, profitText: currency.change(g.profit, compact: true))
        }
    }

    @ViewBuilder private func decisions(_ sum: GroupHomeSummary, _ look: PlayerLook) -> some View {
        if !sum.waiting.isEmpty {
            Button {
                MBHaptics.play(.tick)
                if sum.waiting.count == 1, let only = sum.waiting.first {
                    onPick(only.entity, .board)
                } else {
                    withAnimation(MBMotion.enter) { spread.toggle() }
                }
            } label: {
                HStack(spacing: MB.Space.s) {
                    Text("\(sum.totalWaiting) \(sum.totalWaiting == 1 ? "decision waits" : "decisions wait") for the board")
                        .mbText(.button, color: look.buttonInk)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: MB.Space.s)
                    MBIconView(.chevron, size: 14, color: look.buttonInk)
                        .rotationEffect(.degrees(spread ? 90 : 0))
                }
                .padding(.horizontal, MB.Space.l)
                .frame(maxWidth: .infinity, minHeight: MB.Space.touch)
                .background(RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous).fill(look.button))
                .contentShape(Rectangle())
            }
            .buttonStyle(MBPressStyle())
            .accessibilityIdentifier("group-decisions")
            if spread {
                ForEach(sum.waiting) { (w: GroupHomeSummary.Waiting) in
                    GroupLinkRow(title: "\(w.count) board \(w.count == 1 ? "decision" : "decisions")", detail: w.entity.name, look: look,
                                 identifier: "group-needs-\(w.entity.id)") { onPick(w.entity, .board) }
                }
            }
        }
    }

    private func rows(_ sum: GroupHomeSummary, _ look: PlayerLook) -> some View {
        let currency: Currency = engine.homeCurrency
        return VStack(spacing: 0) {
            GroupLinkRow(icon: .team, title: "People", detail: "\(sum.staff) staff", look: look, identifier: "group-home-tab-People") { onPage(.people) }
            GroupLinkRow(icon: .projects, title: "Work", detail: sum.jobs == 0 ? "No jobs going" : (sum.jobs == 1 ? "1 job going" : "\(sum.jobs) jobs going"), look: look,
                         identifier: "group-home-tab-Work") { onPage(.work) }
            GroupLinkRow(icon: .storefront, title: "Brand",
                         detail: sum.offers == 0 ? BrandWords.label(score: engine.groupBrandValue().score) : (sum.offers == 1 ? "1 offer" : "\(sum.offers) offers"),
                         look: look, identifier: "group-brand") { onPage(.brand) }
            if sum.companies > 1 {
                GroupLinkRow(icon: .group, title: "Who owns what", detail: "", look: look, identifier: "group-structure") { onPage(.structure) }
            }
            GroupLinkRow(icon: .chartUp, title: "Results", detail: currency.change(sum.profit, compact: true) + " a month", look: look,
                         identifier: "group-results") { onPage(.results) }
        }
    }
}

struct GroupResultsPage: View {
    @Environment(GameStore.self) var store
    var engine: GameEngine

    var body: some View {
        let list: [GroupEntity] = GroupEntities.cached(store) ?? GroupEntities.build(engine)
        let sum: GroupHomeSummary? = store.summary("groupHome") { (e: GameEngine) -> GroupHomeSummary in GroupHomeSummary.make(e, list: list, team: store.teamOverviewNow) }
        LookPage(title: "Results") {
            if let sum { figures(sum) }
        }
    }

    private func figures(_ sum: GroupHomeSummary) -> some View {
        let currency: Currency = engine.homeCurrency
        let low: Double = sum.trend.min() ?? 0
        let high: Double = sum.trend.max() ?? 0
        var rows: [MBFigureItem] = [
            MBFigureItem(label: "Estimated profit this month", value: currency.change(sum.profit, compact: true), tint: MB.change(sum.profit)),
            MBFigureItem(label: "Companies", value: "\(sum.companies)"),
        ]
        if sum.trend.count >= 2 {
            rows.append(MBFigureItem(label: "Lowest in \(sum.trend.count) days", value: currency.compact(low)))
            rows.append(MBFigureItem(label: "Highest in \(sum.trend.count) days", value: currency.compact(high)))
        }
        return VStack(alignment: .leading, spacing: MB.Space.m) {
            MBFigureList(rows: rows, identifier: "group-figures")
            if low < high {
                VStack(alignment: .leading, spacing: MB.Space.s) {
                    Text("Group value, last \(sum.trend.count) days").mbText(.cardTitle, color: MB.ink)
                    MBSparkline(points: sum.trend, tone: (sum.trend.last ?? 0) >= (sum.trend.first ?? 0) ? .gain : .loss,
                                spoken: "Low \(currency.compact(low)), high \(currency.compact(high))")
                        .frame(height: 44)
                }
                .accessibilityIdentifier("group-value-chart")
            }
        }
    }
}

struct GroupLinkRow: View {
    var icon: MBIcon? = nil
    let title: String
    let detail: String
    let look: PlayerLook
    let identifier: String
    let action: () -> Void
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        let words: AnyLayout = type.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: MB.Space.xxs)) : AnyLayout(HStackLayout(spacing: MB.Space.s))
        return Button {
            MBHaptics.play(.tick)
            action()
        } label: {
            HStack(spacing: MB.Space.s) {
                if let icon { MBIconView(icon, size: MB.Icon.m, color: look.ink).frame(width: 24) }
                words {
                    Text(title).mbText(.name, color: look.ink).multilineTextAlignment(.leading)
                    if !type.isAccessibilitySize { Spacer(minLength: MB.Space.s) }
                    Text(detail).mbText(.body, color: look.soft).multilineTextAlignment(type.isAccessibilitySize ? .leading : .trailing)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                MBIconView(.chevron, size: 14, color: look.soft)
            }
            .frame(maxWidth: .infinity, minHeight: 46)
            .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
        .overlay(alignment: .bottom) { Rectangle().fill(look.line).frame(height: 1) }
        .accessibilityIdentifier(identifier)
    }
}

struct GroupBrandPage: View {
    @Environment(GameStore.self) var store
    var engine: GameEngine

    var body: some View {
        let list: [GroupEntity] = GroupEntities.cached(store) ?? GroupEntities.build(engine)
        let franchisors: [GroupEntity] = list.filter { (g: GroupEntity) -> Bool in engine.isFranchisor(companyID: g.companyID) }
        LookPage(title: "Brand") {
            VStack(alignment: .leading, spacing: MB.Space.l) {
                GroupBrandLine(engine: engine)
                ForEach(franchisors) { (g: GroupEntity) in
                    VStack(alignment: .leading, spacing: MB.Space.s) {
                        Text(g.name).mbText(.cardTitle, color: MB.ink)
                        FranchisingEntry(companyID: g.companyID)
                    }
                }
                ForEach(list) { (g: GroupEntity) in
                    GroupEntityOffers(engine: engine, entity: g)
                }
                HostingSection(engine: engine)
            }
        }
    }
}
