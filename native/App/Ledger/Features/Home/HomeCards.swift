import SwiftUI

enum HomeMoney {
    static func signed(_ v: Double, code: String) -> String {
        MBDecisionCard.signed(v, code: code)
    }
}

struct NetWorthBankCard: View, Equatable {
    let summary: NetWorthSummary
    @Environment(GameStore.self) private var store

    nonisolated static func == (a: NetWorthBankCard, b: NetWorthBankCard) -> Bool { a.summary == b.summary }

    var body: some View {
        MBBankCard(summary: summary.card, style: .net, onTap: { store.openApp(.stats) })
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
        VStack(alignment: .leading, spacing: MB.Space.m) {
            Text("Net worth over time").mbText(.cardTitle)
            MBSegmented(selection: $range, items: NetWorthCardRange.allCases, title: { $0.rawValue }, style: .range, label: "Range")
            MBGlowChart(points: summary.series[range] ?? [], range: range, labels: summary.labels[range] ?? [],
                        valueLabels: summary.valueLabels[range] ?? [], accessibilityValue: summary.spoken[range] ?? "")
                .frame(height: 104)
                .accessibilityValue(summary.spoken[range] ?? "")
            if (summary.series[range]?.count ?? 0) >= 2 {
                HStack(spacing: MB.Space.s) {
                    MBPill(text: HomeMoney.signed(change, code: summary.currencyCode),
                           direction: change > 0.5 ? .up : change < -0.5 ? .down : .flat)
                    Text(changeCaption).mbText(.caption, color: MB.inkSoft)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("home-networth-chart")
    }
}

struct WeekCard: View, Equatable {
    let summary: WeekCardSummary
    let currencyCode: String
    @Environment(GameStore.self) private var store

    nonisolated static func == (a: WeekCard, b: WeekCard) -> Bool { a.summary == b.summary && a.currencyCode == b.currencyCode }

    private var glow: Color? {
        switch summary.inProfit {
        case true?: return MB.gain
        case false?: return MB.loss
        case nil: return nil
        }
    }

    var body: some View {
        let code: String = currencyCode
        VStack(alignment: .leading, spacing: MB.Space.s) {
            HStack(alignment: .top) {
                Text("This week").mbText(.cardTitle)
                Spacer(minLength: MB.Space.s)
                MBRoundButton(icon: .arrowUpRight, label: "Open reports", size: 32) {
                    store.openApp(.stats, request: .reports(.week))
                }
            }
            MBRollingFigure(value: summary.profit, format: { (v: Double) -> String in HomeMoney.signed(v, code: code) },
                            tint: summary.profit < -0.5 ? MB.loss : nil)
                .mbText(.bigFigure)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            MBBarSlots(values: summary.slots, labels: summary.labels, currentIndex: summary.currentIndex, spoken: summary.spoken)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .mbCard()
        .background(alignment: .topTrailing) {
            if let glow {
                RadialGradient(colors: [glow.opacity(0.22), .clear], center: .topTrailing, startRadius: 0, endRadius: 120)
                    .clipShape(RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous))
                    .allowsHitTesting(false)
            }
        }
        .accessibilityIdentifier("home-week")
    }
}

struct RewardsCard: View, Equatable {
    let summary: RewardsCardSummary
    let onlySeason: Bool
    @Environment(GameStore.self) private var store

    nonisolated static func == (a: RewardsCard, b: RewardsCard) -> Bool { a.summary == b.summary && a.onlySeason == b.onlySeason }

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Rewards ready").mbSmallText(12, 800, MB.brassInk)
                    Text("\(summary.count)").mbText(.heroFigure, color: MB.brassInk)
                }
                Spacer(minLength: MB.Space.s)
                MBArt(.file("icon.gift"), contentMode: .fit)
                    .frame(width: 40, height: 40)
                    .accessibilityHidden(true)
            }
            Spacer(minLength: 0)
            Button(action: claim) {
                HStack(spacing: MB.Space.xs) {
                    Text("Claim")
                    MBIconView(.arrowRight, size: 14, color: MB.brassInk)
                }
            }
            .buttonStyle(MBSecondaryButtonStyle(size: .regular, onGold: true))
            .accessibilityIdentifier("home-claim")
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(MB.Space.l)
        .mbFeatureCard()
        .accessibilityElement(children: .contain)
    }

    private func claim() {
        if onlySeason {
            MBHaptics.play(.tick)
            store.openSeasonPass()
            return
        }
        MBHaptics.play(.rewardRise)
        MBSound.play(.reward)
        store.claimAllRewards()
    }
}

struct CompanyCard: View, Equatable {
    enum Flash: Equatable { case gain, loss }

    let summary: CompanyCardSummary
    let wide: Bool
    let first: Bool
    var flash: Flash? = nil
    @Environment(GameStore.self) private var store

    nonisolated static func == (a: CompanyCard, b: CompanyCard) -> Bool {
        a.summary == b.summary && a.wide == b.wide && a.first == b.first && a.flash == b.flash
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
            VStack(alignment: .leading, spacing: 0) {
                MBPictureBand(art: summary.picture, kind: summary.kindLine.uppercased(),
                              status: (text: summary.statusText, state: summary.status), height: wide ? 84 : 66)
                    .mbBreathe(enabled: summary.isOpen)
                VStack(alignment: .leading, spacing: 4) {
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
                            .frame(width: wide ? 120 : 64, height: 30)
                    }
                    if wide && !summary.reason.isEmpty {
                        Text(summary.reason).mbText(.caption, color: summary.status == .bad ? MB.loss : MB.caution).lineLimit(1)
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, MB.Space.s)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous).fill(MB.cardBottom))
            .clipShape(RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous))
            .mbEdgeFlash(flashColor, radius: MB.Radius.card)
        }
        .buttonStyle(MBPressStyle())
        .mbGrowSource(.company(summary.id))
        .coachAnchor(.homeCompany, enabled: first)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(summary.name), \(summary.statusText), \(summary.weekProfitSpoken)")
        .accessibilityHint("Opens the company")
        .accessibilityIdentifier("home-company-\(summary.id)")
    }
}

struct GoalCard: View, Equatable {
    let summary: GoalCardSummary
    @Environment(GameStore.self) private var store

    nonisolated static func == (a: GoalCard, b: GoalCard) -> Bool { a.summary == b.summary }

    var body: some View {
        Button {
            MBHaptics.play(.tick)
            store.openGoals(tab: summary.tab, focus: summary.focus)
        } label: {
            HStack(spacing: MB.Space.m) {
                MBIconView(.flag, size: 18, color: MB.brass)
                    .frame(width: 36, height: 36)
                    .mbWell()
                VStack(alignment: .leading, spacing: 2) {
                    Text(summary.ready ? "Rewards ready (\(summary.count))" : summary.label)
                        .mbText(.micro, color: summary.ready ? MB.gain : MB.inkSoft)
                    Text(summary.title).mbText(.name, color: MB.ink).lineLimit(2)
                }
                Spacer(minLength: MB.Space.s)
                MBIconView(.chevron, size: 14, color: MB.inkFaint)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .mbCard()
        }
        .buttonStyle(MBPressStyle())
        .coachAnchor(.goalCard)
        .accessibilityIdentifier("home-goal")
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
        MBEmptyState(drawing: .glyph(.factory), title: "Pick a trade, see the full start-up cost, then decide.",
                     actionTitle: "Choose a trade", action: { store.push(.newCompany, on: .company) })
            .frame(maxWidth: .infinity)
            .mbCard()
            .accessibilityIdentifier("home-new-company")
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
