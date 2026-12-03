import SwiftUI
import Simulation

struct NetWorthHeroCard: View, Equatable {
    let summary: NetWorthSummary
    @Environment(GameStore.self) private var store
    @ObservedObject private var season = SeasonModel.shared

    nonisolated static func == (a: NetWorthHeroCard, b: NetWorthHeroCard) -> Bool { a.summary == b.summary }

    private var skin: MBBankCardSkin {
        MBSkinCatalog.skin(season.pass.equipped[SeasonReward.Kind.bankCard.rawValue])
    }

    private var gradient: LinearGradient {
        guard let tint = skin.tint else { return MB.bankGold }
        return LinearGradient(colors: [tint, tint.opacity(0.55)], startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    private var direction: MBPill.Direction {
        summary.change > 0.5 ? .up : summary.change < -0.5 ? .down : .flat
    }

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            Button {
                MBHaptics.play(.tick)
                store.openApp(.profile, request: .stats)
            } label: {
                band
            }
            .buttonStyle(MBPressStyle())
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(summary.card.spoken)
            .accessibilityHint("Opens your stats")
            .accessibilityIdentifier("home-networth")
            MBGlowChart(points: summary.series, range: .month, labels: summary.labels, valueLabels: summary.valueLabels,
                        accessibilityValue: summary.spoken)
                .frame(height: MBGlowChart.height)
                .accessibilityIdentifier("home-networth-chart")
        }
        .padding(.horizontal, MB.Space.snug)
        .padding(.top, MB.Space.snug)
        .padding(.bottom, MB.Space.xs)
        .padding(-MB.Space.l)
        .mbCard()
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { store.events.heroFrame = $0 }
        .accessibilityElement(children: .contain)
    }

    private var band: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: MB.Space.s) {
                Text("Net worth").mbText(.micro, color: MB.inkBright.opacity(0.72)).lineLimit(1)
                Spacer(minLength: MB.Space.s)
                if summary.series.count >= 2 {
                    MBPill(text: summary.changeText + " \u{00B7} 30 days", direction: direction)
                }
            }
            MBMoney(amount: summary.total, currency: summary.card.currency, role: .heroFigure)
                .minimumScaleFactor(0.6)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, MB.Space.m)
        .padding(.vertical, MB.Space.snug)
        .mbBankSurface(radius: MB.Radius.well, gradient: gradient, picture: skin.art)
        .contentShape(Rectangle())
    }
}

struct CompanyCard: View, Equatable {
    let summary: CompanyCardSummary
    var onOpen: (() -> Void)? = nil
    @Environment(GameStore.self) private var store

    nonisolated static func == (a: CompanyCard, b: CompanyCard) -> Bool { a.summary == b.summary }

    var body: some View {
        Button {
            MBHaptics.play(.tick)
            if let onOpen { onOpen() } else { store.push(.company(summary.id)) }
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
                            MBRollingFigure(value: summary.weekProfit, format: { (v: Double) -> String in
                                MBMoneyFormat.parts(v, currency: summary.currency, signed: true, short: true).text
                            }, tint: summary.weekProfit < -0.5 ? MB.loss : nil)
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
        Button {
            MBHaptics.play(.tick)
            store.push(.company(summary.id))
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
                VStack(alignment: .trailing, spacing: MB.Space.xxs) {
                    MBRollingFigure(value: summary.weekProfit, format: { (v: Double) -> String in
                        MBMoneyFormat.parts(v, currency: summary.currency, signed: true, short: true).text
                    }, tint: summary.weekProfit < -0.5 ? MB.loss : nil)
                        .mbText(.rowFigure)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                    MBStatusPill(text: summary.statusText, state: summary.status)
                }
            }
            .padding(.horizontal, MB.Space.m)
            .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
            .contentShape(Rectangle())
            .mbEdgeFlash(flashColor, radius: MB.Radius.control)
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

struct HomeCompaniesBox: View, Equatable {
    let rows: [CompanyCardSummary]
    let total: Int
    let flashes: [Int: HomeCompanyRow.Flash]
    let showAll: () -> Void

    nonisolated static func == (a: HomeCompaniesBox, b: HomeCompaniesBox) -> Bool {
        a.rows == b.rows && a.total == b.total && a.flashes == b.flashes
    }

    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(rows.enumerated()), id: \.element.id) { (index: Int, c: CompanyCardSummary) in
                if index > 0 {
                    Rectangle().fill(MB.hairFaint).frame(height: MB.Stroke.hair).padding(.horizontal, MB.Space.m)
                }
                HomeCompanyRow(summary: c, first: index == 0, flash: flashes[c.id])
            }
            if total > rows.count {
                Rectangle().fill(MB.hairFaint).frame(height: MB.Stroke.hair).padding(.horizontal, MB.Space.m)
                Button {
                    MBHaptics.play(.tick)
                    showAll()
                } label: {
                    HStack(spacing: MB.Space.s) {
                        Text("Show all \(total)").mbText(.name, color: MB.brass)
                        Spacer(minLength: MB.Space.s)
                        MBIconView(.chevron, size: MB.Icon.s, color: MB.inkFaint)
                    }
                    .padding(.horizontal, MB.Space.m)
                    .frame(maxWidth: .infinity, minHeight: MB.Space.touch, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(MBPressStyle())
                .accessibilityIdentifier("show-all-companies")
            }
        }
        .padding(-MB.Space.l)
        .mbCard()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("home-companies-box")
    }
}

struct HomeGoalsTile: View, Equatable {
    let summary: GoalsTileSummary
    @Environment(GameStore.self) private var store

    nonisolated static func == (a: HomeGoalsTile, b: HomeGoalsTile) -> Bool { a.summary == b.summary }

    private var progressText: String {
        [summary.tierText, summary.xpText].filter { (s: String) -> Bool in !s.isEmpty }.joined(separator: " \u{00B7} ")
    }

    var body: some View {
        Button {
            MBHaptics.play(.tick)
            open()
        } label: {
            VStack(alignment: .leading, spacing: MB.Space.xs) {
                HStack(spacing: MB.Space.s) {
                    MBIconView(.trophy, size: MB.Icon.m, color: MB.brass)
                    Text("Goals").mbText(.name, color: MB.ink).lineLimit(1)
                    if summary.ready > 0 {
                        Text("\(summary.ready) ready").mbText(.micro, color: MB.brass).lineLimit(1)
                    }
                    Spacer(minLength: MB.Space.s)
                    if !progressText.isEmpty {
                        Text(progressText).mbText(.caption, color: MB.inkSoft).lineLimit(1)
                    }
                    MBIconView(.chevron, size: MB.Icon.s, color: MB.inkFaint)
                }
                MBProgressBar(fraction: summary.fraction)
            }
            .padding(.horizontal, MB.Space.m)
            .padding(.vertical, MB.Space.s)
            .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
        .padding(-MB.Space.l)
        .mbCard()
        .coachAnchor(.goalCard, enabled: summary.ready > 0)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(summary.ready > 0 ? "Goals, \(summary.ready) ready, \(progressText)" : "Goals, \(progressText)")
        .accessibilityIdentifier("home-goals")
    }

    private func open() {
        if summary.ready == 0 {
            store.openGoals()
        } else if summary.seasonOnly {
            store.openGoals(tab: .season)
        } else {
            store.openClaimableGoals()
        }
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
                     actionTitle: "Choose a trade", action: { store.push(.newCompany) })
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
                            Text(MBMoneyFormat.parts(c.weekProfit, currency: c.currency, signed: true, short: true).text)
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
