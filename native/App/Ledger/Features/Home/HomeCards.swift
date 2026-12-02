import SwiftUI
import Simulation

enum HomeMoney {
    static func signed(_ v: Double, code: String) -> String {
        MBDecisionCard.signed(v, code: code)
    }
}

struct NetWorthBankCard: View, Equatable {
    let summary: NetWorthSummary
    @Environment(GameStore.self) private var store
    @ObservedObject private var season = SeasonModel.shared

    nonisolated static func == (a: NetWorthBankCard, b: NetWorthBankCard) -> Bool { a.summary == b.summary }

    var body: some View {
        MBBankCard(summary: summary.card, style: .net, skin: MBSkinCatalog.skin(season.pass.equipped[SeasonReward.Kind.bankCard.rawValue]), onTap: { store.openApp(.stats) })
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { store.events.heroFrame = $0 }
            .accessibilityIdentifier("home-networth")
    }
}

struct NetWorthChartCard: View, Equatable {
    let summary: NetWorthSummary
    @Binding var range: NetWorthCardRange

    nonisolated static func == (a: NetWorthChartCard, b: NetWorthChartCard) -> Bool { a.summary == b.summary && a.range == b.range }

    private var changeCaption: String {
        switch range {
        case .week: return "in 7 days"
        case .month: return "in 30 days"
        case .year: return "in a year"
        }
    }

    var body: some View {
        let change: Double = summary.change[range] ?? 0
        VStack(alignment: .leading, spacing: MB.Space.s) {
            HStack(alignment: .center, spacing: MB.Space.s) {
                VStack(alignment: .leading, spacing: MB.Space.xs) {
                    Text("Net worth over time").mbText(.cardTitle).lineLimit(1)
                    if (summary.series[range]?.count ?? 0) >= 2 {
                        HStack(spacing: MB.Space.s) {
                            MBPill(text: HomeMoney.signed(change, code: summary.currencyCode),
                                   direction: change > 0.5 ? .up : change < -0.5 ? .down : .flat)
                            Text(changeCaption).mbText(.caption, color: MB.inkSoft).lineLimit(1)
                        }
                    }
                }
                Spacer(minLength: MB.Space.s)
                MBSegmented(selection: $range, items: NetWorthCardRange.allCases, title: { $0.rawValue }, style: .range, label: "Range")
            }
            MBGlowChart(points: summary.series[range] ?? [], range: range, labels: summary.labels[range] ?? [],
                        valueLabels: summary.valueLabels[range] ?? [], accessibilityValue: summary.spoken[range] ?? "")
                .frame(height: 110)
                .accessibilityValue(summary.spoken[range] ?? "")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("home-networth-chart")
    }
}

struct CompanyCard: View, Equatable {
    let summary: CompanyCardSummary
    var onOpen: (() -> Void)? = nil
    @Environment(GameStore.self) private var store

    nonisolated static func == (a: CompanyCard, b: CompanyCard) -> Bool { a.summary == b.summary }

    var body: some View {
        let code: String = summary.currencyCode
        Button {
            MBHaptics.play(.tick)
            if let onOpen { onOpen() } else { store.push(.company(summary.id), on: .company) }
        } label: {
            VStack(alignment: .leading, spacing: 0) {
                MBPictureBand(art: summary.picture, kind: summary.kindLine.uppercased(),
                              status: (text: summary.statusText, state: summary.status), height: 66)
                    .mbBreathe(enabled: summary.isOpen)
                    .overlay(alignment: .bottom) {
                        if let world = summary.world { WorldStrip(scene: world, style: .compact) }
                    }
                VStack(alignment: .leading, spacing: MB.Space.xs) {
                    Text(summary.name).mbText(.name, color: MB.ink).lineLimit(1)
                    HStack(alignment: .center, spacing: MB.Space.s) {
                        VStack(alignment: .leading, spacing: 0) {
                            MBRollingFigure(value: summary.weekProfit, format: { (v: Double) -> String in HomeMoney.signed(v, code: code) },
                                            tint: summary.weekProfit < -0.5 ? MB.loss : nil)
                                .mbText(.cardFigure)
                                .lineLimit(1)
                                .minimumScaleFactor(0.6)
                            Text("this week").mbText(.caption, color: MB.inkSoft)
                        }
                        Spacer(minLength: 0)
                        MBSparkline(points: summary.spark, tone: summary.weekProfit < 0 ? .loss : .gain)
                            .frame(width: 64, height: 30)
                    }
                }
                .padding(.horizontal, MB.Space.m)
                .padding(.vertical, MB.Space.s)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous).fill(MB.cardBottom))
            .clipShape(RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous))
        }
        .buttonStyle(MBPressStyle())
        .mbGrowSource(.company(summary.id))
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(summary.name), \(summary.statusText), \(summary.weekProfitSpoken)")
        .accessibilityHint("Opens the company")
        .accessibilityIdentifier("home-company-\(summary.id)")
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

    var body: some View {
        let code: String = summary.currencyCode
        Button {
            MBHaptics.play(.tick)
            store.push(.company(summary.id), on: .company)
        } label: {
            HStack(spacing: MB.Space.m) {
                MBCrestWell(art: summary.crest, size: .s44, label: summary.name)
                    .mbBreathe(enabled: summary.isOpen)
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(summary.name).mbText(.name, color: MB.ink).lineLimit(1)
                    if summary.reason.isEmpty {
                        Text(summary.kindLine).mbText(.caption, color: MB.inkSoft).lineLimit(1)
                    } else {
                        Text(summary.reason).mbText(.caption, color: summary.status == .bad ? MB.loss : MB.caution).lineLimit(1)
                    }
                }
                Spacer(minLength: MB.Space.xs)
                MBSparkline(points: summary.spark, tone: summary.weekProfit < 0 ? .loss : .gain)
                    .frame(width: 44, height: 24)
                VStack(alignment: .trailing, spacing: MB.Space.xxs) {
                    MBRollingFigure(value: summary.weekProfit, format: { (v: Double) -> String in HomeMoney.signed(v, code: code) },
                                    tint: summary.weekProfit < -0.5 ? MB.loss : nil)
                        .mbText(.rowFigure)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                    MBStatusPill(text: summary.statusText, state: summary.status)
                }
            }
            .padding(.horizontal, MB.Space.m)
            .frame(maxWidth: .infinity, minHeight: 68, maxHeight: 68, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous).fill(MB.cardBottom))
            .clipShape(RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous))
            .mbEdgeFlash(flashColor, radius: MB.Radius.card)
        }
        .buttonStyle(MBPressStyle())
        .mbGrowSource(.company(summary.id))
        .foundingArrival(companyID: summary.id)
        .coachAnchor(.homeCompany, enabled: first)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(summary.name), \(summary.statusText), \(summary.weekProfitSpoken)")
        .accessibilityHint("Opens the company")
        .accessibilityIdentifier("home-company-\(summary.id)")
    }
}

struct HomeTilesRow: View, Equatable {
    let week: WeekCardSummary
    let currencyCode: String
    let rewardCount: Int
    let onlySeason: Bool
    let goal: GoalCardSummary?
    let waiting: Int
    @Environment(GameStore.self) private var store
    @State private var holding: Int?
    @State private var rewardsFrame: CGRect = .zero

    nonisolated static func == (a: HomeTilesRow, b: HomeTilesRow) -> Bool {
        a.week == b.week && a.currencyCode == b.currencyCode && a.rewardCount == b.rewardCount && a.onlySeason == b.onlySeason
            && a.goal == b.goal && a.waiting == b.waiting
    }

    var body: some View {
        let code: String = currencyCode
        let shownRewards: Int = holding ?? rewardCount
        HStack(spacing: MB.Space.s) {
            tile("Week", id: "home-week", spoken: week.spoken, action: { store.openApp(.stats, request: .reports(.week)) }) {
                MBRollingFigure(value: week.profit, format: { (v: Double) -> String in HomeMoney.signed(v, code: code) },
                                tint: week.profit < -0.5 ? MB.loss : nil)
            }
            tile("Rewards", id: "home-rewards", spoken: "\(shownRewards) rewards ready", action: claim) {
                Text("\(shownRewards)").foregroundStyle(shownRewards > 0 ? MB.brass : MB.ink)
                    .contentTransition(.numericText(value: Double(shownRewards)))
            }
            .onGeometryChange(for: CGRect.self) { (p: GeometryProxy) -> CGRect in p.frame(in: .global) } action: { (r: CGRect) in rewardsFrame = r }
            .coachAnchor(.goalCard, enabled: rewardCount > 0)
            tile("Goal", id: "home-goal", spoken: goal?.title ?? "No goal", action: { store.openGoals(tab: goal?.tab, focus: goal?.focus) }) {
                Text(goal.map { (g: GoalCardSummary) -> String in "\(Int((g.fraction * 100).rounded()))%" } ?? "\u{2013}")
            }
            tile("Waiting", id: "home-waiting", spoken: "\(waiting) waiting", action: { store.openApp(.inbox) }) {
                Text("\(waiting)").foregroundStyle(waiting > 0 ? MB.brass : MB.ink)
            }
        }
        .animation(MBMotion.enter, value: shownRewards)
        .accessibilityElement(children: .contain)
    }

    private func tile<Figure: View>(_ title: String, id: String, spoken: String, action: @escaping () -> Void,
                                    @ViewBuilder figure: () -> Figure) -> some View {
        Button {
            MBHaptics.play(.tick)
            action()
        } label: {
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                Text(title).mbText(.micro, color: MB.inkSoft).lineLimit(1)
                figure()
                    .mbText(.rowFigure)
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
            }
            .padding(.horizontal, MB.Space.s)
            .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: MB.Radius.well, style: .continuous).fill(MB.well))
            .overlay(RoundedRectangle(cornerRadius: MB.Radius.well, style: .continuous).strokeBorder(MB.hairFaint, lineWidth: 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
        .accessibilityElement(children: .combine)
        .accessibilityLabel(spoken)
        .accessibilityIdentifier(id)
    }

    private func claim() {
        if rewardCount == 0 {
            store.openGoals()
            return
        }
        if onlySeason {
            store.openSeasonPass()
            return
        }
        let claims: [RewardClaim] = store.claimAllRewards()
        let frames: [String: CGRect] = Dictionary(claims.map { (c: RewardClaim) -> (String, CGRect) in (c.id, rewardsFrame) }, uniquingKeysWith: { (a: CGRect, _: CGRect) -> CGRect in a })
        ClaimCascade.play(claims, from: frames, pill: "home")
        holding = claims.count
        withAnimation(MBMotion.timed(.easeOut, 0.6)) { holding = 0 }
    }
}

struct StripCard: View {
    let title: String
    let icon: MBIcon
    let action: () -> Void

    var body: some View {
        Button {
            MBHaptics.play(.tick)
            action()
        } label: {
            HStack(spacing: MB.Space.m) {
                MBIconView(icon, size: 16, color: MB.brass)
                Text(title).mbText(.name, color: MB.ink).lineLimit(1)
                Spacer(minLength: MB.Space.s)
                MBIconView(.chevron, size: 14, color: MB.inkFaint)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .mbCard()
        }
        .buttonStyle(MBPressStyle())
    }
}

struct StartCompanyCard: View {
    @Environment(GameStore.self) private var store

    var body: some View {
        MBEmptyState(drawing: .emptyHome, title: "Pick a trade, see the full start-up cost, then decide.",
                     actionTitle: "Choose a trade", action: { store.push(.newCompany, on: .company) })
            .frame(maxWidth: .infinity)
            .mbCard()
            .accessibilityIdentifier("empty-home")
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
                            Text(HomeMoney.signed(c.weekProfit, code: c.currencyCode))
                                .mbText(.rowFigure, color: c.weekProfit < 0 ? MB.loss : MB.ink)
                        }
                    }
                    .buttonStyle(MBPressStyle())
                }
                if canStart {
                    Button("Start a company", action: start)
                        .buttonStyle(MBSecondaryButtonStyle(size: .regular))
                        .padding(.top, MB.Space.l)
                        .accessibilityIdentifier("home-new-company")
                }
            }
            .padding(.horizontal, MB.Space.page)
        }
        .accessibilityIdentifier("all-companies-list")
    }
}
