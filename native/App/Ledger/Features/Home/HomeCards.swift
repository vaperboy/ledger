import SwiftUI
import Countries
import Simulation

struct HomeTopBar: View {
    let header: HomeHeaderSummary
    let unread: Int
    let showsGold: Bool
    @Environment(GameStore.self) private var store
    @Environment(\.dynamicTypeSize) private var type
    @State private var feedback: FeedbackModel?

    private static let circle = LookTone.scrimColour.color.opacity(0.55)

    var body: some View {
        Group {
            if type.isAccessibilitySize {
                VStack(alignment: .leading, spacing: MB.Space.s) {
                    profile
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: MB.Space.s) { trailing }
                        VStack(alignment: .leading, spacing: MB.Space.s) { trailing }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                HStack(spacing: MB.Space.s) {
                    profile
                    Spacer(minLength: MB.Space.s)
                    trailing
                }
            }
        }
        .foregroundStyle(LookTone.white.color)
        .padding(.horizontal, MB.Space.page)
        .padding(.vertical, MB.Space.xs)
        .mbFeedbackHost($feedback)
    }

    private var profile: some View {
        Button {
            MBHaptics.play(.tick)
            store.openProfile()
        } label: {
            HStack(spacing: MB.Space.m) {
                MBLevelAvatar(look: ProfileLocal.shared.avatar, level: header.level, progress: header.levelProgress)
                VStack(alignment: .leading, spacing: 0) {
                    Text(header.name).mbText(.name, color: .white).lineLimit(type.isAccessibilitySize ? 3 : 1).minimumScaleFactor(0.6)
                    Text("Level \(header.level), \(header.dateText)").mbText(.caption, color: .white).lineLimit(type.isAccessibilitySize ? 4 : 1).minimumScaleFactor(0.7)
                }
            }
            .frame(minHeight: MB.Space.touch)
            .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
        .layoutPriority(1)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(header.name), level \(header.level), \(header.dateText)")
        .accessibilityHint("Opens your profile")
        .accessibilityIdentifier("home-profile")
    }

    @ViewBuilder private var trailing: some View {
        if OnlineLink.shared.quality == .offline || OnlineLink.shared.quality == .reconnecting {
            MBLinkMark()
        }
        FeedbackHeaderButton(place: "Home", model: $feedback)
        if showsGold { MBGoldPill(id: "home", showsPlus: false) }
        round(.edit, "Change background and card", "home-look") {
            WardrobeFocus.shared.part = .appLook
            store.push(.customise)
        }
        round(.bell, "Inbox", "home-bell") { store.openApp(.inbox) }
            .overlay(alignment: .topTrailing) {
                if unread > 0 { MBBadge(count: unread).mbCornerPin(MB.Space.touch * 0.15) }
            }
            .accessibilityValue(unread > 0 ? "\(unread) unread" : "")
    }

    private func round(_ icon: MBIcon, _ label: String, _ id: String, action: @escaping () -> Void) -> some View {
        Button {
            MBHaptics.play(.tick)
            action()
        } label: {
            MBIconView(icon, size: MB.Icon.m, color: .white)
                .frame(width: MB.Space.touch, height: MB.Space.touch)
                .background(Circle().fill(Self.circle))
                .contentShape(Circle())
        }
        .buttonStyle(MBScalePressStyle(scale: 0.94))
        .accessibilityLabel(label)
        .accessibilityIdentifier(id)
    }
}

struct HomeNetWorth: View {
    let summary: MBGlossCardSummary
    @Environment(GameStore.self) private var store
    @Environment(\.dynamicTypeSize) private var type

    private var changeLine: String {
        guard let change = summary.change else { return "" }
        if abs(change) < 0.5 { return "No change in 30 days" }
        return summary.currency.amount(abs(change)) + (change > 0 ? " more than 30 days ago" : " less than 30 days ago")
    }

    var body: some View {
        Button {
            MBHaptics.play(.tick)
            store.openApp(.profile, request: .stats)
        } label: {
            VStack(alignment: .leading, spacing: 0) {
                Text(summary.label).mbText(.body, color: .white)
                Text(summary.currency.amount(summary.amount))
                    .font(MBFont.custom(size: 46, weight: 300, figure: true, relativeTo: .largeTitle, type: type))
                    .contentTransition(.numericText())
                    .lineLimit(1)
                    .minimumScaleFactor(0.4)
                if !changeLine.isEmpty {
                    Text(changeLine).mbText(.body, color: .white).fixedSize(horizontal: false, vertical: true)
                }
            }
            .foregroundStyle(LookTone.white.color)
            .mbPictureText()
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { store.events.heroFrame = $0 }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(summary.spoken)
        .accessibilityHint("Opens your records")
        .accessibilityIdentifier("home-networth")
    }
}

struct HomeShortcuts: View {
    let goals: GoalsTileSummary
    let look: PlayerLook
    @Environment(GameStore.self) private var store
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        HStack(alignment: .top, spacing: MB.Space.s) {
            item(.bank, "Bank", id: "home-bank") { store.openApp(.bank) }
            item(.chartUp, "Invest", id: "home-market", locked: !store.appOpen(.market)) { store.openApp(.market) }
            item(.trophy, "Goals", id: "home-goals", badge: goals.ready) { openGoals() }
            item(.grid, "More", id: "home-more", locked: store.tabLockReason(.phone) != nil) { store.selectTab(.phone, resetRoot: true) }
        }
        .accessibilityElement(children: .contain)
    }

    private func item(_ icon: MBIcon, _ title: String, id: String, badge: Int = 0, locked: Bool = false, action: @escaping () -> Void) -> some View {
        Button {
            MBHaptics.play(.tick)
            action()
        } label: {
            VStack(spacing: MB.Space.snug) {
                MBIconView(locked ? .lock : icon, size: MB.Icon.l, color: look.ink.opacity(locked ? 0.6 : 1))
                    .frame(width: 48, height: 48)
                    .background(Circle().fill(look.tile))
                    .overlay(alignment: .topTrailing) {
                        if !locked && badge > 0 { MBBadge(count: badge).mbCornerPin(4) }
                    }
                if !type.isAccessibilitySize {
                    Text(title).mbText(.caption, color: look.ink).lineLimit(1).minimumScaleFactor(0.7)
                }
            }
            .frame(maxWidth: .infinity, minHeight: MB.Space.touch)
            .contentShape(Rectangle())
        }
        .buttonStyle(MBScalePressStyle(scale: 0.94))
        .accessibilityLabel(title)
        .accessibilityValue(locked ? "Locked" : (badge > 0 ? "\(badge) ready" : ""))
        .accessibilityShowsLargeContentViewer {
            MBIconView(icon, size: 22, color: look.ink)
            Text(title)
        }
        .accessibilityIdentifier(id)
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
    let look: PlayerLook
    @Binding var range: HomeProfitRange

    static let chartHeight: CGFloat = 40

    static func chartHeight(points: Int) -> CGFloat { points >= 2 ? chartHeight : 0 }

    private var series: HomeProfitSeries { summary.of(range) }

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            HStack(spacing: MB.Space.s) {
                Text("Profit this " + range.rawValue).mbText(.caption, color: look.soft).lineLimit(2).accessibilityIdentifier("home-profit-title")
                Spacer(minLength: MB.Space.s)
                MBPillToggle(selection: $range, items: HomeProfitRange.allCases, title: { $0.title },
                             identifier: { "profit-range-" + $0.rawValue }, label: "Profit period")
                    .fixedSize()
            }
            HStack(alignment: .center, spacing: MB.Space.m) {
                Text(summary.currency.change(series.total))
                    .mbText(.cardFigure, color: look.money(series.total))
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .layoutPriority(1)
                if series.points.count >= 2 {
                    MBGlowLine(points: series.points, label: "Profit by " + range.rawValue, spoken: series.spoken,
                               height: Self.chartHeight)
                        .id(range)
                } else {
                    Text(range.emptyText).mbText(.caption, color: look.soft).lineLimit(3)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                        .accessibilityLabel("Profit by " + range.rawValue).accessibilityValue(series.spoken)
                }
            }
        }
        .padding(.vertical, MB.Space.s)
        .overlay(alignment: .top) { Rectangle().fill(look.line).frame(height: 1) }
        .overlay(alignment: .bottom) { Rectangle().fill(look.line).frame(height: 1) }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("home-profit")
    }
}

struct HomeCompanyTile: View, Equatable {
    enum Flash: Equatable { case gain, loss }

    let summary: CompanyCardSummary
    let look: PlayerLook
    let first: Bool
    var flash: Flash? = nil
    @Environment(GameStore.self) private var store
    @Environment(\.dynamicTypeSize) private var type

    nonisolated static func == (a: HomeCompanyTile, b: HomeCompanyTile) -> Bool {
        a.summary == b.summary && a.look == b.look && a.first == b.first && a.flash == b.flash
    }

    private var flashColor: Color? {
        switch flash {
        case .gain?: return MB.gain
        case .loss?: return MB.loss
        case nil: return nil
        }
    }

    private var width: CGFloat { type.isAccessibilitySize ? 240 : 142 }

    var body: some View {
        Button {
            MBHaptics.play(.tick)
            store.push(.company(summary.id))
        } label: {
            VStack(alignment: .leading, spacing: 0) {
                MBArt(EmpireArt.trade(summary.identity.tradeID), contentMode: .fit)
                    .padding(.vertical, MB.Space.xxs)
                    .frame(width: width, height: 62)
                    .background(TradeTint.of(summary.identity.tradeID))
                VStack(alignment: .leading, spacing: 0) {
                    Text(summary.name).mbText(.name, color: look.ink).lineLimit(type.isAccessibilitySize ? 3 : 1)
                    Text(summary.currency.change(summary.weekProfit, compact: true)).mbText(.rowFigure, color: look.money(summary.weekProfit)).lineLimit(1).minimumScaleFactor(0.6)
                    Text(summary.isOpen ? "this week" : summary.statusText).mbText(.micro, color: look.soft).lineLimit(1).minimumScaleFactor(0.7)
                }
                .padding(.horizontal, MB.Space.m)
                .padding(.vertical, MB.Space.snug)
                .frame(width: width, alignment: .leading)
            }
            .background(look.tile)
            .clipShape(RoundedRectangle(cornerRadius: MB.Radius.stage, style: .continuous))
            .mbEdgeFlash(flashColor, radius: MB.Radius.stage)
            .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
        .foundingArrival(companyID: summary.id)
        .coachAnchor(.homeCompany, enabled: first)
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel("\(summary.name), \(summary.kindLine), \(summary.statusText), \(summary.identity.standing.word), \(summary.weekSpoken)")
        .accessibilityHint("Opens the business")
        .accessibilityIdentifier("home-company-\(summary.id)")
    }
}

struct HomeCompaniesSection: View, Equatable {
    let rows: [CompanyCardSummary]
    let total: Int
    let canStart: Bool
    let look: PlayerLook
    let flashes: [Int: HomeCompanyTile.Flash]
    let showAll: () -> Void
    @Environment(GameStore.self) private var store

    nonisolated static func == (a: HomeCompaniesSection, b: HomeCompaniesSection) -> Bool {
        a.rows == b.rows && a.total == b.total && a.canStart == b.canStart && a.look == b.look && a.flashes == b.flashes
    }

    var body: some View {
        if rows.isEmpty {
            StartCompanyCard()
        } else {
            VStack(alignment: .leading, spacing: MB.Space.s) {
                ScrollView(.horizontal) {
                    HStack(alignment: .top, spacing: MB.Space.m) {
                        ForEach(Array(rows.enumerated()), id: \.element.id) { (index: Int, c: CompanyCardSummary) in
                            HomeCompanyTile(summary: c, look: look, first: index == 0, flash: flashes[c.id])
                        }
                        if canStart { startTile }
                    }
                    .padding(.horizontal, MB.Space.page)
                }
                .scrollIndicators(.hidden)
                .padding(.horizontal, -MB.Space.page)
                if total > rows.count {
                    Button {
                        MBHaptics.play(.tick)
                        showAll()
                    } label: {
                        Text("See all \(total) businesses").mbText(.buttonS, color: look.ink)
                            .frame(maxWidth: .infinity, minHeight: MB.Space.touch)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(MBPressStyle())
                    .accessibilityIdentifier("show-all-companies")
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("home-companies-box")
        }
    }

    private var startTile: some View {
        Button {
            MBHaptics.play(.tick)
            store.push(.newCompany)
        } label: {
            VStack(spacing: MB.Space.s) {
                MBIconView(.plus, size: MB.Icon.l, color: look.ink)
                Text("Start a business").mbText(.caption, color: look.ink).multilineTextAlignment(.center)
            }
            .padding(MB.Space.s)
            .frame(width: 110)
            .frame(minHeight: 118, maxHeight: .infinity)
            .background(RoundedRectangle(cornerRadius: MB.Radius.stage, style: .continuous).fill(look.tile))
            .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
        .accessibilityIdentifier("home-new-company")
    }
}

struct StartCompanyCard: View {
    @Environment(GameStore.self) private var store

    var body: some View {
        MBEmptyState(drawing: .emptyHome, title: "Pick a trade, see the full start-up cost, then decide.",
                     actionTitle: "Start a business", action: { store.push(.newCompany) }, actionID: "home-start-business")
            .frame(maxWidth: .infinity)
            .padding(MB.Space.l)
            .mbGlassPanel(radius: MB.Radius.card)
            .coachAnchor(.startBusiness)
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
