import SwiftUI
import GameCore
import Businesses
import Simulation
import Countries
import Events

enum GroupPage: String, Hashable, CaseIterable {
    case people, work, brand, structure, results, partners, giving
    case companies, chain, office, goals, add, more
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
    var companiesValue: Double
    var brandLabel: String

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
        let worth: Double = list.reduce(0) { (a: Double, g: GroupEntity) -> Double in a + g.yourValue }
        let offers: Int = GroupDealsSummary.make(e, memberIDs: list.map { (g: GroupEntity) -> Int in g.companyID }).asks.count
        return GroupHomeSummary(waiting: waiting, totalWaiting: total, trend: Array(hist.companies.suffix(30)),
                                profit: profit, staff: staff, companies: list.count, offers: offers,
                                jobs: ProjectBoardRows.active(e).count, change: e.companiesChange(days: 30),
                                companiesValue: worth, brandLabel: BrandWords.label(score: e.groupBrandValue().score))
    }
}

struct GroupHome: View {
    @ObservedObject private var partners = PartnerSharesModel.shared
    @Environment(GameStore.self) var store
    @Environment(\.mbTabActive) private var tabActive
    var engine: GameEngine
    var onAdd: () -> Void
    var onPick: (GroupEntity, GroupSection) -> Void
    var onPage: (GroupPage) -> Void
    @State private var spread = false
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        let list: [GroupEntity] = GroupEntities.cached(store, live: tabActive) ?? GroupEntities.build(engine)
        let sum: GroupHomeSummary? = store.summary("groupHome", live: tabActive) { (e: GameEngine) -> GroupHomeSummary in GroupHomeSummary.make(e, list: list, team: store.teamOverviewNow) }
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
        let underValue: String = sum?.companies == 0 ? "No company right now" : changeText
        return HStack(alignment: .bottom, spacing: MB.Space.m) {
            VStack(alignment: .leading, spacing: 0) {
                GroupNameButton(name: engine.groupName)
                VStack(alignment: .leading, spacing: 0) {
                    Text(currency.amount(sum?.companiesValue ?? 0))
                        .mbText(.pageFigure, color: .white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                    if !underValue.isEmpty { Text(underValue).mbText(.caption, color: .white).fixedSize(horizontal: false, vertical: true) }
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
            tiles(list, look)
            if list.count < 2 && partners.offers.isEmpty && partners.buybacks.incoming.isEmpty { growWords(list.isEmpty, look) }
            if let sum { decisions(sum, look) }
            PartnerSharesSection(part: .decisions)
            if let sum { rows(sum, look) }
        }
    }

    @ViewBuilder private func tiles(_ list: [GroupEntity], _ look: PlayerLook) -> some View {
        let map = GroupTreemap(blocks: blocks(list, LookTone.of(PlayerLook.equippedBackgroundID()).blocks),
                               open: { (b: GroupBlock) in if let g = list.first(where: { $0.id == b.entityID }) { onPick(g, .overview) } },
                               openRest: { (_: [Int]) in onPage(.companies) })
        if list.isEmpty {
            addPlot(look)
        } else if list.count == 1 {
            let pair: AnyLayout = type.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: MB.Space.s)) : AnyLayout(HStackLayout(spacing: MB.Space.s))
            pair {
                map.coachAnchor(.groupCard)
                addPlot(look).frame(width: type.isAccessibilitySize ? nil : 128)
            }
        } else {
            map.coachAnchor(.groupCard)
        }
    }

    private func addPlot(_ look: PlayerLook) -> some View {
        Button {
            MBHaptics.play(.tick)
            onAdd()
        } label: {
            VStack(alignment: .leading, spacing: MB.Space.xs) {
                ArtImage(source: ArtAsset.source("prop.field"), size: CGSize(width: 96, height: 88), contentMode: .fit) {
                    MBIconView(.building, size: MB.Icon.l, color: look.soft)
                }
                .frame(maxWidth: .infinity)
                Spacer(minLength: 0)
                HStack(spacing: MB.Space.xs) {
                    MBIconView(.plus, size: MB.Icon.s, color: look.buttonInk)
                        .frame(width: 28, height: 28)
                        .background(Circle().fill(look.button))
                    Text("Add to group").mbText(.name, color: look.ink).multilineTextAlignment(.leading)
                }
            }
            .padding(MB.Space.s)
            .frame(maxWidth: .infinity, minHeight: GroupTreemap.height(count: 1))
            .background(RoundedRectangle(cornerRadius: MB.Radius.stage, style: .continuous).fill(look.tile))
            .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
        .accessibilityLabel("Add to group")
        .accessibilityIdentifier("empty-group")
    }

    private func growWords(_ empty: Bool, _ look: PlayerLook) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xxs) {
            Text(empty ? "Your group is empty." : "One company so far.").mbText(.name, color: look.ink)
            Text(empty ? "Start a company or buy one. It will stand here." : "Start or buy another. It moves in next door.")
                .mbText(.body, color: look.soft)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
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
            let alone: Company? = list.count == 1 ? engine.state.company(g.companyID) : nil
            return GroupBlock(id: g.companyID, entityID: g.id, name: g.name, tradeID: tradeID,
                       hue: style.theme, mark: style.badge, logoID: engine.companyLogoID(companyID: g.companyID),
                       backdropID: engine.companyBackdrop(companyID: g.companyID),
                       tint: own ?? tintByID[g.companyID] ?? TradeTint.pale(0x8A93A0),
                       value: g.yourValue,
                       valueText: alone.map { (c: Company) -> String in "\(engine.tradeName(c)) in \(engine.cityName(c))" } ?? (g.ownsPart ? "Your part " : "") + currency.compact(g.yourValue), profit: g.profit, profitText: currency.change(g.profit, compact: true))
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
                    Text("Vote")
                        .mbText(.button, color: look.button)
                        .padding(.horizontal, MB.Space.l)
                        .frame(minHeight: 36)
                        .background(Capsule().fill(look.buttonInk))
                }
                .padding(.leading, MB.Space.l)
                .padding(.trailing, MB.Space.s)
                .padding(.vertical, MB.Space.s)
                .frame(maxWidth: .infinity, minHeight: MB.Space.touch)
                .background(RoundedRectangle(cornerRadius: MB.Radius.stage, style: .continuous).fill(look.button))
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
            GroupLinkRow(icon: .chartUp, title: "Results",
                         detail: sum.companies == 0 ? "Nothing yet" : (sum.companies > 1 ? currency.change(sum.profit, compact: true) + " in 30 days" : "Profit by month"), look: look,
                         identifier: "group-results") { onPage(.results) }
            GroupLinkRow(icon: .storefront, title: "Brand",
                         detail: sum.companies == 0 ? "No name yet" : (sum.offers == 0 ? sum.brandLabel : (sum.offers == 1 ? "1 offer" : "\(sum.offers) offers")),
                         look: look, identifier: "group-brand", waits: sum.offers > 0) { onPage(.brand) }
            GroupLinkRow(title: "More", detail: sum.companies > 1 ? "Chain, goals, partners and 5 more" : "Companies, partners, giving",
                         look: look, identifier: "group-more") { onPage(.more) }
        }
    }
}

struct GroupMorePage: View {
    @Environment(GameStore.self) var store
    var engine: GameEngine
    var onPage: (GroupPage) -> Void

    var body: some View {
        let list: [GroupEntity] = GroupEntities.cached(store) ?? GroupEntities.build(engine)
        let companies: Int = list.reduce(0) { $0 + $1.members.count }
        let trophies: Int = TrophyList.unlocked(engine).filter { $0.id.hasPrefix("yg_") }.count
        let look: PlayerLook = PlayerLook.current(store)
        let others: Int = engine.state.companies.filter { (c: Company) -> Bool in c.status.isLive }.reduce(0) { (n: Int, c: Company) -> Int in
            n + engine.jvStakes(companyID: c.id).filter { (s: JointVenture.Stake) -> Bool in !s.isYou }.count
        }
        let partners: Int = others + PartnerSharesModel.shared.held.count
        LookPage(title: "More", detail: engine.groupName) {
            VStack(alignment: .leading, spacing: MB.Space.s) {
                Text("Everything else in your group.").mbText(.body, color: look.soft)
                VStack(spacing: 0) {
                    GroupLinkRow(icon: .building, title: "Companies", detail: "\(companies)", look: look, identifier: "group-companies") { onPage(.companies) }
                    GroupLinkRow(icon: .handshake, title: "Partners", detail: partners == 0 ? "No partners yet" : "\(partners)", look: look, identifier: "group-partners") { onPage(.partners) }
                    GroupLinkRow(icon: .gift, title: "Giving back", detail: "Help your city", look: look, identifier: "group-giving") { onPage(.giving) }
                    GroupLinkRow(icon: .trophy, title: "Year trophies", detail: trophies == 0 ? "None yet" : "\(trophies)", look: look,
                                 identifier: "group-trophies") { store.push(.trophies) }
                }
                YearTrophyStrip()
                if companies < 2 {
                    Text("Comes with your second company").mbText(.cardTitle, color: MB.ink)
                }
                VStack(spacing: 0) {
                    second(.goals, icon: .trophy, title: "Goals for the year", detail: "Reach one and win a year trophy", identifier: "group-goals", companies, look)
                    second(.chain, icon: .suppliers, title: "Chain", detail: "They sell to each other", identifier: "group-chain", companies, look)
                    second(.office, icon: .building, title: "Head office", detail: "One team for all", identifier: "group-head-office", companies, look)
                    second(.structure, icon: .group, title: "Who owns what", detail: "The whole picture", identifier: "group-structure", companies, look)
                }
            }
        }
    }

    private func second(_ page: GroupPage, icon: MBIcon, title: String, detail: String, identifier: String, _ companies: Int, _ look: PlayerLook) -> some View {
        GroupLinkRow(icon: icon, title: title, detail: detail, look: look, identifier: identifier) { onPage(page) }
            .disabled(companies < 2)
            .opacity(companies < 2 ? 0.45 : 1)
    }
}

struct GroupResultsSummary: ScreenSummary {
    struct Line: Equatable, Sendable, Identifiable {
        var id: String
        var name: String
        var profit: Double
    }

    struct Problem: Equatable, Sendable {
        var companyID: Int
        var name: String
        var sentence: String
    }

    var profit: Double
    var sales: Double
    var kept: Double?
    var monthChange: Double?
    var months: [Int]
    var series: [Double]
    var lines: [Line]
    var problem: Problem?

    static let shownMonths = 12

    static func monthName(_ index: Int) -> String {
        let names: [String] = GameCalendar.monthNames
        return names[((index % names.count) + names.count) % names.count]
    }

    static func labelled(_ months: [Int], count: Int = 4) -> [String] {
        guard months.count > count, count > 1 else { return months.map { (m: Int) -> String in monthName(m) } }
        return (0..<count).map { (n: Int) -> String in monthName(months[n * (months.count - 1) / (count - 1)]) }
    }

    static func change(_ closed: [Double]) -> Double? {
        guard closed.count >= 2 else { return nil }
        let before: Double = closed[closed.count - 2]
        guard abs(before) > 1 else { return nil }
        return (closed[closed.count - 1] - before) / abs(before)
    }

    static func worst(_ lines: [Line]) -> Line? {
        lines.filter { (l: Line) -> Bool in l.profit < -0.5 }.min { (a: Line, b: Line) -> Bool in a.profit < b.profit }
    }

    @MainActor static func make(_ e: GameEngine, list: [GroupEntity]) -> GroupResultsSummary {
        let cur: Currency = e.homeCurrency
        var sales: Double = 0
        var byMonth: [Int: Double] = [:]
        var companies: [Company] = []
        var lines: [Line] = []
        for g in list {
            lines.append(Line(id: g.id, name: g.name, profit: g.profit))
            for id in g.members {
                sales += e.businessResults(companyID: id)?.lastThirtyDays.sales ?? 0
                guard let co = e.state.company(id) else { continue }
                companies.append(co)
                for m in co.activityHistory { byMonth[m.monthIndex, default: 0] += m.profit }
            }
        }
        let profit: Double = list.reduce(0) { (a: Double, g: GroupEntity) -> Double in a + g.profit }
        let now: Int = GameCalendar.monthIndex(week: e.state.week)
        let closed: [Int] = Array(byMonth.keys.filter { (m: Int) -> Bool in m < now }.sorted().suffix(shownMonths - 1))
        let closedValues: [Double] = closed.map { (m: Int) -> Double in byMonth[m] ?? 0 }
        return GroupResultsSummary(profit: profit, sales: sales, kept: sales > 0.5 ? profit / sales : nil,
                                   monthChange: change(closedValues), months: closed + [now], series: closedValues + [profit],
                                   lines: lines.sorted { (a: Line, b: Line) -> Bool in a.profit > b.profit },
                                   problem: problem(e, companies: companies, cur: cur))
    }

    @MainActor private static func problem(_ e: GameEngine, companies: [Company], cur: Currency) -> Problem? {
        let each: [Line] = companies.map { (c: Company) -> Line in
            Line(id: String(c.id), name: c.name, profit: e.businessResults(companyID: c.id)?.lastThirtyDays.estimatedProfit ?? 0)
        }
        if let line = worst(each), let co = companies.first(where: { (c: Company) -> Bool in String(c.id) == line.id }) {
            let limit: SalesLimit = e.salesLimit(co)
            let why: String = limit.kind == .unknown ? e.companyHealth(co).healthReason : limit.text
            return Problem(companyID: co.id, name: co.name,
                           sentence: "\(co.name) lost \(cur.compact(abs(line.profit))) in the last 30 days. " + ended(why))
        }
        if let co = companies.first(where: { (c: Company) -> Bool in e.salesLimit(c).kind == .stopped }) {
            return Problem(companyID: co.id, name: co.name, sentence: "\(co.name): " + ended(e.salesLimit(co).text))
        }
        return nil
    }

    static func ended(_ text: String) -> String {
        text.isEmpty || text.hasSuffix(".") ? text : text + "."
    }
}

struct GroupResultsPage: View {
    @Environment(GameStore.self) var store
    var engine: GameEngine
    var onFix: (Int) -> Void

    var body: some View {
        let list: [GroupEntity] = GroupEntities.cached(store) ?? GroupEntities.build(engine)
        let home: GroupHomeSummary? = store.summary("groupHome") { (e: GameEngine) -> GroupHomeSummary in GroupHomeSummary.make(e, list: list, team: store.teamOverviewNow) }
        let sum: GroupResultsSummary? = store.summary("groupResults") { (e: GameEngine) -> GroupResultsSummary in GroupResultsSummary.make(e, list: list) }
        let look: PlayerLook = PlayerLook.current(store)
        LookPage(title: "Results", detail: engine.groupName) {
            VStack(alignment: .leading, spacing: MB.Space.l) {
                if let sum {
                    headline(sum, look)
                    if sum.series.count >= 2 { trend(sum, look) }
                    bars(sum, look)
                    facts(sum, look)
                    if let problem = sum.problem { fix(problem, look) }
                }
                if let home { value(home, look) }
            }
        }
    }

    private func headline(_ sum: GroupResultsSummary, _ look: PlayerLook) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Profit, last 30 days").mbText(.body, color: look.soft)
            Text(engine.homeCurrency.change(sum.profit))
                .mbText(.pageFigure, color: look.money(sum.profit))
                .lineLimit(1)
                .minimumScaleFactor(0.5)
        }
        .accessibilityElement(children: .combine)
    }

    private func trend(_ sum: GroupResultsSummary, _ look: PlayerLook) -> some View {
        let currency: Currency = engine.homeCurrency
        let labels: [String] = GroupResultsSummary.labelled(sum.months)
        return VStack(spacing: MB.Space.xs) {
            MBGlowLine(points: sum.series, label: "Profit by month",
                       spoken: "Low \(currency.compact(sum.series.min() ?? 0)), high \(currency.compact(sum.series.max() ?? 0))")
            HStack(spacing: 0) {
                ForEach(Array(labels.enumerated()), id: \.offset) { (p: (offset: Int, element: String)) in
                    if p.offset > 0 { Spacer(minLength: MB.Space.xs) }
                    Text(p.element).mbText(.caption, color: look.soft)
                }
            }
            .accessibilityHidden(true)
        }
        .accessibilityIdentifier("group-profit-chart")
    }

    private func bars(_ sum: GroupResultsSummary, _ look: PlayerLook) -> some View {
        let currency: Currency = engine.homeCurrency
        let most: Double = max(1, sum.lines.map { (l: GroupResultsSummary.Line) -> Double in abs(l.profit) }.max() ?? 1)
        return VStack(spacing: MB.Space.m) {
            ForEach(sum.lines) { (l: GroupResultsSummary.Line) in
                VStack(spacing: MB.Space.xs) {
                    HStack(alignment: .firstTextBaseline, spacing: MB.Space.s) {
                        Text(l.name).mbText(.body, color: look.ink).lineLimit(2)
                        Spacer(minLength: MB.Space.s)
                        Text(currency.change(l.profit)).mbText(.name, color: look.ink)
                    }
                    MBProgressBar(fraction: abs(l.profit) / most, tint: l.profit < -0.5 ? MB.loss : MB.gain, height: 7)
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("group-result-\(l.id)")
            }
        }
    }

    private func facts(_ sum: GroupResultsSummary, _ look: PlayerLook) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .top, spacing: MB.Space.l) { figures(sum, look) }
            VStack(alignment: .leading, spacing: MB.Space.m) { figures(sum, look) }
        }
        .padding(MB.Space.card)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: MB.Radius.stage, style: .continuous).fill(look.tile))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("group-figures")
    }

    @ViewBuilder private func figures(_ sum: GroupResultsSummary, _ look: PlayerLook) -> some View {
        fact(engine.homeCurrency.compact(sum.sales), "sales", look)
        if let kept = sum.kept { fact(Figures.percent(kept, decimals: 0), "you keep", look) }
        if let change = sum.monthChange { fact(Figures.percentChange(change, decimals: 0), "last month against\nthe one before", look) }
    }

    private func fact(_ figure: String, _ words: String, _ look: PlayerLook) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xxs) {
            Text(figure).mbText(.cardFigure, color: look.ink).lineLimit(1).mbFixedUnlessLarge()
            Text(words).mbText(.caption, color: look.soft).mbFixedUnlessLarge()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private func fix(_ problem: GroupResultsSummary.Problem, _ look: PlayerLook) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            Text(problem.sentence).mbText(.body, color: look.ink).fixedSize(horizontal: false, vertical: true)
            Button {
                MBHaptics.play(.tick)
                onFix(problem.companyID)
            } label: {
                Text("Fix \(problem.name)").lineLimit(1).frame(maxWidth: .infinity)
            }
            .buttonStyle(MBPrimaryButtonStyle(size: .large))
            .accessibilityIdentifier("group-results-fix")
        }
    }

    @ViewBuilder private func value(_ sum: GroupHomeSummary, _ look: PlayerLook) -> some View {
        let currency: Currency = engine.homeCurrency
        let low: Double = sum.trend.min() ?? 0
        let high: Double = sum.trend.max() ?? 0
        if low < high {
            VStack(alignment: .leading, spacing: MB.Space.s) {
                Text("Group value, last \(sum.trend.count) days").mbText(.cardTitle, color: MB.ink)
                MBSparkline(points: sum.trend, tone: (sum.trend.last ?? 0) >= (sum.trend.first ?? 0) ? .gain : .loss,
                            spoken: "Low \(currency.compact(low)), high \(currency.compact(high))")
            }
            .accessibilityIdentifier("group-value-chart")
        }
        MBFigureList(rows: valueRows(sum, low: low, high: high), identifier: "group-value-figures")
    }

    private func valueRows(_ sum: GroupHomeSummary, low: Double, high: Double) -> [MBFigureItem] {
        let currency: Currency = engine.homeCurrency
        var rows: [MBFigureItem] = [MBFigureItem(label: "Companies", value: "\(sum.companies)")]
        if sum.trend.count >= 2 {
            rows.append(MBFigureItem(label: "Lowest in \(sum.trend.count) days", value: currency.compact(low)))
            rows.append(MBFigureItem(label: "Highest in \(sum.trend.count) days", value: currency.compact(high)))
        }
        return rows
    }
}

struct GroupLinkRow: View {
    var icon: MBIcon? = nil
    let title: String
    let detail: String
    let look: PlayerLook
    let identifier: String
    var waits = false
    let action: () -> Void
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        let words: AnyLayout = type.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: MB.Space.xxs)) : AnyLayout(HStackLayout(spacing: MB.Space.s))
        return Button {
            MBHaptics.play(.tick)
            action()
        } label: {
            HStack(spacing: MB.Space.s) {
                if let icon { MBIconView(icon, size: MB.Icon.m, color: look.accent).frame(width: 24) }
                words {
                    Text(title).mbText(.name, color: look.ink).multilineTextAlignment(.leading)
                    if !type.isAccessibilitySize { Spacer(minLength: MB.Space.s) }
                    Text(detail).mbText(.name, color: waits ? look.accent : look.ink).multilineTextAlignment(type.isAccessibilitySize ? .leading : .trailing)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.vertical, type.isAccessibilitySize ? MB.Space.snug : 0)
            .frame(maxWidth: .infinity, minHeight: MB.Space.touch)
            .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
        .overlay(alignment: .bottom) { Rectangle().fill(look.line).frame(height: 1) }
        .accessibilityIdentifier(identifier)
    }
}

struct GroupBrandSummary: ScreenSummary {
    struct Name: Equatable, Sendable, Identifiable {
        var id: Int
        var name: String
        var line: String
        var awareness: Double
        var tradeID: String
        var logoID: String
        var hue: String
        var mark: String
    }

    static let littleKnown: Double = 30

    var names: [Name]

    var headline: String {
        guard let best = names.first else { return "No name is known yet" }
        return names.count > 1 ? "\(best.name) is your best-known name" : "\(best.name) is your name"
    }

    static func line(units: Int, reviews: Int, rating: Double, awareness: Double) -> String {
        if units > 0 { return Figures.counted(units, "franchise unit", "franchise units") }
        if reviews > 0 { return "Rated \(rating.oneDecimal) of 5" }
        return StandingWords.awareness(awareness)
    }

    @MainActor static func make(_ e: GameEngine) -> GroupBrandSummary {
        let names: [Name] = e.state.companies.filter { (c: Company) -> Bool in c.status.isLive }.map { (c: Company) -> Name in
            let style: (theme: String, badge: String) = e.companyStyle(companyID: c.id)
            let units: Int = e.isFranchisor(companyID: c.id) ? e.franchiseSystem(companyID: c.id)["units"].array.count : 0
            return Name(id: c.id, name: c.name,
                        line: line(units: units, reviews: Reviews.count(c), rating: Reviews.rating(c), awareness: c.awareness),
                        awareness: c.awareness, tradeID: c.type, logoID: e.companyLogoID(companyID: c.id), hue: style.theme, mark: style.badge)
        }
        return GroupBrandSummary(names: names.sorted { (a: Name, b: Name) -> Bool in
            a.awareness != b.awareness ? a.awareness > b.awareness : a.id < b.id
        })
    }
}

struct GroupBrandPage: View {
    @Environment(GameStore.self) var store
    var engine: GameEngine

    var body: some View {
        let list: [GroupEntity] = GroupEntities.cached(store) ?? GroupEntities.build(engine)
        let franchisors: [GroupEntity] = list.filter { (g: GroupEntity) -> Bool in engine.isFranchisor(companyID: g.companyID) }
        let sum: GroupBrandSummary? = store.summary("groupBrandNames") { (e: GameEngine) -> GroupBrandSummary in GroupBrandSummary.make(e) }
        let look: PlayerLook = PlayerLook.current(store)
        LookPage(title: "Brand", detail: engine.groupName) {
            VStack(alignment: .leading, spacing: MB.Space.l) {
                if let sum {
                    Text(sum.headline)
                        .mbText(.pageTitle, color: look.ink)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader)
                    names(sum, look)
                }
                OneNameCard()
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

    private func names(_ sum: GroupBrandSummary, _ look: PlayerLook) -> some View {
        VStack(spacing: 0) {
            ForEach(sum.names) { (n: GroupBrandSummary.Name) in
                HStack(spacing: MB.Space.m) {
                    LogoTile(logoID: n.logoID, tradeID: n.tradeID, hue: n.hue, mark: n.mark, size: 44)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: MB.Space.xxs) {
                        Text(n.name).mbText(.name, color: look.ink).lineLimit(2)
                        Text(n.line).mbText(.caption, color: look.soft)
                    }
                    Spacer(minLength: MB.Space.s)
                    VStack(alignment: .trailing, spacing: MB.Space.xxs) {
                        Text(Figures.percentPoints(n.awareness, decimals: 0))
                            .mbText(.name, color: n.awareness < GroupBrandSummary.littleKnown ? look.loss : look.ink)
                        Text("know it").mbText(.caption, color: look.soft)
                    }
                }
                .padding(.vertical, MB.Space.s)
                .overlay(alignment: .top) { Rectangle().fill(look.line).frame(height: 1) }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("group-brand-name-\(n.id)")
            }
        }
    }
}
