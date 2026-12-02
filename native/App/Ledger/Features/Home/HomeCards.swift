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

struct CompanyCard: View, Equatable {
    enum Flash: Equatable { case gain, loss }

    let summary: CompanyCardSummary
    let wide: Bool
    let first: Bool
    var flash: Flash? = nil
    var onOpen: (() -> Void)? = nil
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
            if let onOpen { onOpen() } else { store.push(.company(summary.id), on: .company) }
        } label: {
            VStack(alignment: .leading, spacing: 0) {
                MBPictureBand(art: summary.picture, kind: summary.kindLine.uppercased(),
                              status: (text: summary.statusText, state: summary.status), height: wide ? 84 : 66)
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
                            .frame(width: wide ? 120 : 64, height: 30)
                    }
                    if wide && !summary.reason.isEmpty {
                        Text(summary.reason).mbText(.caption, color: summary.status == .bad ? MB.loss : MB.caution).lineLimit(1)
                    }
                }
                .padding(.horizontal, MB.Space.m)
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
