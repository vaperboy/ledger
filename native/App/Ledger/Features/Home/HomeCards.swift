import SwiftUI
import Countries
import Simulation

struct HomeTopBar: View, Equatable {
    let header: HomeHeaderSummary
    let unread: Int
    let showsGold: Bool
    let greeting: String
    @Environment(GameStore.self) private var store
    @Environment(\.dynamicTypeSize) private var type

    nonisolated static func == (a: HomeTopBar, b: HomeTopBar) -> Bool {
        a.header == b.header && a.unread == b.unread && a.showsGold == b.showsGold && a.greeting == b.greeting
    }

    static func greeting(at date: Date) -> String {
        let hour: Int = Calendar.current.component(.hour, from: date)
        if hour < 12 { return "Morning" }
        if hour < 18 { return "Afternoon" }
        return "Evening"
    }

    var body: some View {
        Group {
            if type.isAccessibilitySize {
                VStack(alignment: .leading, spacing: MB.Space.s) {
                    HStack(spacing: MB.Space.m) {
                        profile(showsText: false)
                        Spacer(minLength: MB.Space.s)
                        trailing
                    }
                    words
                }
            } else {
                HStack(spacing: MB.Space.m) {
                    profile(showsText: true)
                    Spacer(minLength: MB.Space.s)
                    trailing
                }
            }
        }
        .padding(.horizontal, MB.Space.page)
        .padding(.top, MB.Space.snug)
        .padding(.bottom, MB.Space.xs)
    }

    private func profile(showsText: Bool) -> some View {
        Button {
            MBHaptics.play(.tick)
            store.openProfile()
        } label: {
            HStack(spacing: MB.Space.m) {
                MBLevelAvatar(look: ProfileLocal.shared.avatar, level: header.level, progress: header.levelProgress)
                if showsText { words }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(greeting), \(header.name), level \(header.level), \(header.dateText)")
        .accessibilityHint("Opens your profile")
        .accessibilityIdentifier("home-profile")
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(greeting + ",").mbText(.caption, color: MB.inkSoft).lineLimit(1).minimumScaleFactor(0.8)
            Text(header.name).mbText(.screenTitle, color: MB.inkBright).lineLimit(1).minimumScaleFactor(0.55)
            Text("Lv \(header.level) \u{00B7} \(header.dateText)").mbText(.micro, color: MB.brass).lineLimit(1).minimumScaleFactor(0.7)
        }
        .layoutPriority(1)
    }

    @ViewBuilder private var trailing: some View {
        if OnlineLink.shared.quality == .offline || OnlineLink.shared.quality == .reconnecting {
            MBLinkMark()
        }
        if showsGold { MBGoldPill(id: "home", showsPlus: false) }
        Button {
            MBHaptics.play(.tick)
            store.openApp(.inbox)
        } label: {
            MBIconView(.bell, size: MB.Icon.m, color: MB.ink)
                .frame(width: MB.Space.touch, height: MB.Space.touch)
                .mbLiquidGlass(Circle(), fallback: MB.glassButtonFill)
            .overlay(alignment: .topTrailing) {
                if unread > 0 { MBBadge(count: unread).mbCornerPin(MB.Space.touch * 0.15) }
            }
        }
        .buttonStyle(MBScalePressStyle(scale: 0.94))
        .accessibilityLabel("Inbox")
        .accessibilityValue(unread > 0 ? "\(unread) unread" : "")
        .accessibilityIdentifier("home-bell")
    }
}

struct HomeBalanceCard: View, Equatable {
    let summary: MBGlossCardSummary
    let skin: MBBankCardSkin
    @Environment(GameStore.self) private var store

    nonisolated static func == (a: HomeBalanceCard, b: HomeBalanceCard) -> Bool { a.summary == b.summary && a.skin == b.skin }

    var body: some View {
        MBGlossCard(summary: summary, skin: skin, onTap: { store.openApp(.profile, request: .stats) })
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { store.events.heroFrame = $0 }
            .accessibilityHint("Opens your records")
            .accessibilityIdentifier("home-networth")
    }
}

struct HomeActionRow: View {
    let goals: GoalsTileSummary
    @Environment(GameStore.self) private var store

    var body: some View {
        MBGlassGroup(spacing: MB.Space.xs) {
            HStack(alignment: .top, spacing: MB.Space.s) {
                MBActionCircle(icon: .bank, title: "Bank") { store.openApp(.bank) }
                    .accessibilityIdentifier("home-bank")
                MBActionCircle(icon: .chartUp, title: "Invest", locked: !store.appOpen(.market)) { store.openApp(.market) }
                    .accessibilityIdentifier("home-market")
                MBActionCircle(icon: .trophy, title: "Goals", badge: goals.ready) { openGoals() }
                    .accessibilityIdentifier("home-goals")
                MBActionCircle(icon: .grid, title: "More", locked: store.tabLockReason(.phone) != nil) { store.selectTab(.phone, resetRoot: true) }
                    .accessibilityIdentifier("home-more")
            }
        }
        .accessibilityElement(children: .contain)
    }

    private func openGoals() {
        if goals.seasonOnly {
            store.openGoals(tab: .season)
        } else {
            store.openClaimableGoals()
        }
    }
}

struct HomeProfitCard: View {
    let summary: HomeProfitSummary
    @Binding var range: HomeProfitRange

    static let chartHeight: CGFloat = 40

    static func chartHeight(points: Int) -> CGFloat { points >= 2 ? chartHeight : 0 }

    private var series: HomeProfitSeries { summary.of(range) }

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .center, spacing: MB.Space.s) {
                    profitTitle.lineLimit(1).fixedSize()
                    Spacer(minLength: MB.Space.s)
                    toggle.fixedSize()
                }
                VStack(alignment: .leading, spacing: MB.Space.xs) {
                    profitTitle
                    toggle.fixedSize()
                }
            }
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .center, spacing: MB.Space.m) {
                    profitFigure
                    profitChart
                }
                VStack(alignment: .leading, spacing: MB.Space.xs) {
                    profitFigure
                    profitChart
                }
            }
        }
        .padding(MB.Space.m)
        .mbCard()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("home-profit")
    }

    private var profitFigure: some View {
        MBMoney(amount: series.total, currency: summary.currency, role: .cardFigure, kind: .change, shrinksToFit: true)
            .lineLimit(1)
    }

    @ViewBuilder private var profitChart: some View {
        if series.points.count >= 2 {
            MBGlowLine(points: series.points, label: "Profit by " + range.rawValue, spoken: series.spoken,
                       height: Self.chartHeight)
                .id(range)
        } else {
            Text(range.emptyText).mbText(.caption, color: MB.inkFaint).lineLimit(2)
                .frame(maxWidth: .infinity, alignment: .trailing)
                .accessibilityLabel("Profit by " + range.rawValue).accessibilityValue(series.spoken)
        }
    }

    private var profitTitle: some View {
        Text("Profit").mbText(.caption, color: MB.inkSoft).accessibilityIdentifier("home-profit-title")
    }

    private var toggle: some View {
        MBPillToggle(selection: $range, items: HomeProfitRange.allCases, title: { $0.title },
                     identifier: { "profit-range-" + $0.rawValue }, label: "Profit period")
    }
}

struct HomeCompanyRow: View, Equatable {
    enum Flash: Equatable { case gain, loss }

    let summary: CompanyCardSummary
    let first: Bool
    var flash: Flash? = nil
    @Environment(GameStore.self) private var store

    nonisolated static func == (a: HomeCompanyRow, b: HomeCompanyRow) -> Bool {
        a.summary == b.summary && a.first == b.first && a.flash == b.flash
    }

    private var flashColor: Color? {
        switch flash {
        case .gain?: return MB.gain
        case .loss?: return MB.loss
        case nil: return nil
        }
    }

    private var salesLine: String {
        let sales: String = MBMoneyFormat.parts(summary.weekSales, currency: summary.currency, signed: false, short: true).text
        let staff: String = summary.staffCount == 1 ? "1 staff" : "\(summary.staffCount) staff"
        return "Sales " + sales + " \u{00B7} " + staff
    }

    var body: some View {
        Button {
            MBHaptics.play(.tick)
            store.push(.company(summary.id))
        } label: {
            HStack(spacing: MB.Space.m) {
                MBBusinessCrest(art: summary.crest, mark: summary.mark, size: .s44, label: summary.name)
                    .mbBreathe(enabled: summary.isOpen)
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(summary.name).mbText(.name, color: MB.ink).lineLimit(2)
                    Text(summary.kindLine).mbText(.caption, color: MB.inkSoft).lineLimit(1)
                    HStack(alignment: .firstTextBaseline, spacing: MB.Space.xs) {
                        Circle().fill(summary.isOpen ? MB.gain : MB.inkFaint).frame(width: 6, height: 6)
                        Text(summary.statusText + " \u{00B7} " + salesLine).mbText(.caption, color: MB.inkSoft).lineLimit(2)
                    }
                    .accessibilityHidden(true)
                }
                Spacer(minLength: MB.Space.xs)
                VStack(alignment: .trailing, spacing: 0) {
                    MBRollingFigure(value: summary.weekProfit, format: { (v: Double) -> String in
                        MBMoneyFormat.parts(v, currency: summary.currency, signed: true, short: true).text
                    }, tint: summary.weekProfit < -0.5 ? MB.loss : (summary.weekProfit > 0.5 ? MB.gain : nil))
                        .mbText(.rowFigure)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                    Text("est. profit this week").mbText(.micro, color: MB.inkSoft).lineLimit(1).minimumScaleFactor(0.7)
                }
            }
            .padding(.horizontal, MB.Space.m)
            .padding(.vertical, MB.Space.s)
            .frame(maxWidth: .infinity, minHeight: MB.Space.row, alignment: .leading)
            .contentShape(Rectangle())
            .mbEdgeFlash(flashColor, radius: MB.Radius.control)
        }
        .buttonStyle(MBPressStyle())
        .foundingArrival(companyID: summary.id)
        .coachAnchor(.homeCompany, enabled: first)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(summary.name), \(summary.kindLine), \(summary.statusText), \(summary.weekSpoken)")
        .accessibilityHint("Opens the business")
        .accessibilityIdentifier("home-company-\(summary.id)")
    }
}

struct HomeCompaniesSection: View, Equatable {
    let rows: [CompanyCardSummary]
    let total: Int
    let canStart: Bool
    let flashes: [Int: HomeCompanyRow.Flash]
    let showAll: () -> Void
    @Environment(GameStore.self) private var store

    nonisolated static func == (a: HomeCompaniesSection, b: HomeCompaniesSection) -> Bool {
        a.rows == b.rows && a.total == b.total && a.canStart == b.canStart && a.flashes == b.flashes
    }

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            HStack(alignment: .firstTextBaseline, spacing: MB.Space.s) {
                Text("Your businesses").mbText(.cardTitle).accessibilityAddTraits(.isHeader)
                Spacer(minLength: MB.Space.s)
                if total > rows.count {
                    Button {
                        MBHaptics.play(.tick)
                        showAll()
                    } label: {
                        Text("See all \(total)").mbText(.buttonS, color: MB.brass)
                            .frame(minHeight: MB.Space.touch)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(MBPressStyle())
                    .accessibilityIdentifier("show-all-companies")
                }
            }
            if rows.isEmpty {
                StartCompanyCard()
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(rows.enumerated()), id: \.element.id) { (index: Int, c: CompanyCardSummary) in
                        if index > 0 {
                            Rectangle().fill(MB.hairFaint).frame(height: MB.Stroke.hair).padding(.leading, MB.Space.xxl + MB.Space.xl)
                        }
                        HomeCompanyRow(summary: c, first: index == 0, flash: flashes[c.id])
                    }
                }
                .padding(.vertical, MB.Space.xs)
                .mbGlassPanel(radius: MB.Radius.card)
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("home-companies-box")
                if canStart {
                    Button("Start a business") {
                        store.push(.newCompany)
                    }
                    .buttonStyle(MBSecondaryButtonStyle(size: .regular))
                    .accessibilityIdentifier("home-new-company")
                }
            }
        }
    }
}

struct StartCompanyCard: View {
    @Environment(GameStore.self) private var store

    var body: some View {
        MBEmptyState(drawing: .emptyHome, title: "Pick a trade, see the full start-up cost, then decide.",
                     actionTitle: "Start a business", action: { store.push(.newCompany) })
            .frame(maxWidth: .infinity)
            .padding(MB.Space.l)
            .mbGlassPanel(radius: MB.Radius.card)
            .accessibilityIdentifier("empty-home")
    }
}

struct HomeResultSection: View {
    @Environment(GameStore.self) private var store

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            HomeDecisionSlot()
            if store.dayResult.hasResult {
                DayResultCard(player: store.dayResult, offer: store.shownDecision == .offer ? nil : store.engine?.dayOffer, onOpenOffer: { store.openDecision(.offer) })
            }
        }
    }
}

struct AllCompaniesList: View {
    let companies: [CompanyCardSummary]
    let canStart: Bool
    let open: (Int) -> Void
    let start: () -> Void

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                ForEach(companies) { (c: CompanyCardSummary) in
                    Button { open(c.id) } label: {
                        MBRow(title: c.name, subtitle: c.kindLine, chevron: true) {
                            MBArt(c.crest, contentMode: .fit)
                        } trailing: {
                            Text(MBMoneyFormat.parts(c.weekProfit, currency: c.currency, signed: true, short: true).text)
                                .mbText(.rowFigure, color: c.weekProfit < 0 ? MB.loss : MB.ink)
                        }
                    }
                    .buttonStyle(MBPressStyle())
                    .accessibilityIdentifier("all-company-\(c.id)")
                }
                if canStart {
                    Button("Start a business", action: start)
                        .buttonStyle(MBSecondaryButtonStyle(size: .regular))
                        .padding(.top, MB.Space.l)
                        .accessibilityIdentifier("all-new-company")
                }
            }
            .padding(.horizontal, MB.Space.page)
        }
        .accessibilityIdentifier("all-companies-list")
    }
}
