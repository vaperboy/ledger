import SwiftUI
import Countries
import Simulation

struct HomeDateSight: Equatable {
    var text: String
    var seen: Bool

    static func words(_ e: GameEngine) -> String { "\(e.homeCountry.flag) \(e.date)" }

    static func now(engine: GameEngine?, header: String, covered: Bool) -> HomeDateSight {
        HomeDateSight(text: engine.map { (e: GameEngine) -> String in words(e) } ?? header, seen: !covered)
    }

    func rolls(over shown: String) -> String? {
        guard !text.isEmpty, text != shown, seen || shown.isEmpty else { return nil }
        return text
    }
}

struct HomeTopBar: View {
    let header: HomeHeaderSummary
    let unread: Int
    let showsGold: Bool
    @Environment(GameStore.self) private var store
    @Environment(\.dynamicTypeSize) private var type
    @State private var feedback: FeedbackModel?
    @State private var rolledDate = ""

    private var date: String { rolledDate.isEmpty ? dateSight.text : rolledDate }

    private var dateSight: HomeDateSight {
        let filming: Bool = store.dayCover != nil
        let reporting: Bool = store.dayReport != nil
        return HomeDateSight.now(engine: store.engine, header: header.dateText, covered: filming || reporting)
    }

    private static let circle = LookTone.scrimColour.color.opacity(0.55)
    private static let profileRoom: CGFloat = 128

    var body: some View {
        Group {
            if type.isAccessibilitySize {
                stacked
            } else {
                ViewThatFits(in: .horizontal) {
                    row(showsLook: true)
                    row(showsLook: false)
                    stacked
                }
            }
        }
        .foregroundStyle(LookTone.white.color)
        .padding(.horizontal, MB.Space.page)
        .padding(.vertical, MB.Space.xxs)
        .mbFeedbackHost($feedback)
        .task(id: dateSight) {
            guard let next = dateSight.rolls(over: rolledDate) else { return }
            if !rolledDate.isEmpty {
                await MBMotion.sleep(0.45)
                guard !Task.isCancelled else { return }
            }
            withAnimation(MBMotion.roll) { rolledDate = next }
        }
    }

    private var stacked: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            profile
            ViewThatFits(in: .horizontal) {
                HStack(spacing: MB.Space.s) { trailing(showsLook: true) }
                VStack(alignment: .leading, spacing: MB.Space.s) { trailing(showsLook: true) }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func row(showsLook: Bool) -> some View {
        HStack(spacing: MB.Space.s) {
            profile
            Spacer(minLength: 0)
            trailing(showsLook: showsLook)
        }
    }

    private var profile: some View {
        Button {
            MBHaptics.play(.tick)
            store.openProfile()
        } label: {
            HStack(spacing: MB.Space.s) {
                MBLevelAvatar(look: ProfileLocal.shared.avatar, level: header.level, progress: header.levelProgress)
                VStack(alignment: .leading, spacing: 0) {
                    Text(header.name).mbText(.name, color: .white).lineLimit(type.isAccessibilitySize ? 3 : 1).minimumScaleFactor(0.6)
                    levelLine
                }
            }
            .frame(idealWidth: Self.profileRoom, maxWidth: .infinity, minHeight: MB.Space.touch, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
        .layoutPriority(1)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(header.name), level \(header.level), \(dateSight.text)")
        .accessibilityHint("Opens your profile")
        .accessibilityIdentifier("home-profile")
    }

    @ViewBuilder private var levelLine: some View {
        if type.isAccessibilitySize {
            Text("Level \(header.level), \(date)").mbText(.caption, color: .white).contentTransition(.numericText())
        } else {
            ViewThatFits(in: .horizontal) {
                Text("Level \(header.level), \(date)").mbText(.caption, color: .white).contentTransition(.numericText()).fixedSize()
                VStack(alignment: .leading, spacing: 0) {
                    Text("Level \(header.level)").mbText(.caption, color: .white)
                    Text(date).mbText(.caption, color: .white).contentTransition(.numericText())
                }
                .mbFixedUnlessLarge()
            }
        }
    }

    @ViewBuilder private func trailing(showsLook: Bool) -> some View {
        if OnlineLink.shared.quality == .offline || OnlineLink.shared.quality == .reconnecting {
            MBLinkMark()
        }
        FeedbackHeaderButton(place: "Home", model: $feedback)
        if showsGold { MBGoldPill(id: "home", showsPlus: false, short: true) }
        if showsLook {
            round(.edit, "Change background and card", "home-look") {
                WardrobeFocus.shared.part = .appLook
                store.push(.customise)
            }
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
            VStack(spacing: MB.Space.xxs) {
                MBIconView(locked ? .lock : icon, size: MB.Icon.l, color: locked ? look.soft : look.second)
                    .frame(width: MB.Space.touch, height: MB.Space.touch)
                    .background(Circle().fill(look.tile))
                    .overlay(alignment: .topTrailing) {
                        if !locked && badge > 0 { MBBadge(count: badge).mbCornerPin(4).accessibilityHidden(true) }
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
        .coachAnchor(id == "home-bank" ? .homeBank : .homeGoals, enabled: id == "home-bank" || id == "home-goals")
        .accessibilityIdentifier(id)
    }

    private func openGoals() {
        if goals.seasonOnly {
            store.openGoals(tab: .pass)
        } else {
            store.openClaimableGoals()
        }
    }
}

struct HomeProfitCard: View {
    let summary: HomeProfitSummary
    let look: PlayerLook
    @Binding var range: HomeProfitRange
    @Environment(\.dynamicTypeSize) private var type

    static let chartHeight: CGFloat = 40

    static func chartHeight(points: Int) -> CGFloat { points >= 2 ? chartHeight : 0 }

    private var series: HomeProfitSeries { summary.of(range) }
    private var daily: Bool { range == .week && summary.days.count >= 2 }
    private var line: [Double] { daily ? summary.days : series.points }
    private var span: String {
        guard daily else { return range.span(series.points.count) }
        return line.count == 2 ? "1 day ago" : "\(line.count - 1) days ago"
    }

    static func stacks(_ size: DynamicTypeSize) -> Bool { size.isAccessibilitySize }

    private func row(spacing: CGFloat, alignment: VerticalAlignment = .center) -> AnyLayout {
        Self.stacks(type) ? AnyLayout(VStackLayout(alignment: .leading, spacing: MB.Space.xs)) : AnyLayout(HStackLayout(alignment: alignment, spacing: spacing))
    }

    var body: some View {
        let head: AnyLayout = row(spacing: MB.Space.l)
        let figures: AnyLayout = AnyLayout(VStackLayout(alignment: .leading, spacing: 0))
        let foot: AnyLayout = row(spacing: MB.Space.s)
        return VStack(alignment: .leading, spacing: MB.Space.xxs) {
            head {
                figures {
                    Text(range.heading).mbText(.caption, color: look.soft).lineLimit(2).accessibilityIdentifier("home-profit-title")
                    Text(summary.currency.change(series.total))
                        .mbText(.cardFigure, color: look.money(series.total))
                        .contentTransition(.numericText(value: series.total))
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                }
                .layoutPriority(1)
                if line.count >= 2 {
                    MBGlowLine(points: line, label: "Profit by " + range.rawValue, spoken: series.spoken,
                               height: Self.chartHeight)
                        .id(range)
                }
            }
            if line.count < 2 {
                Text(range.emptyText).mbText(.caption, color: look.soft).lineLimit(3)
                    .accessibilityLabel("Profit by " + range.rawValue).accessibilityValue(series.spoken)
            }
            foot {
                if line.count >= 2, let best = line.max() {
                    Text(span + ", best " + summary.currency.change(best, compact: true)).mbText(.micro, color: look.soft).lineLimit(2).minimumScaleFactor(0.7)
                }
                if !Self.stacks(type) { Spacer(minLength: MB.Space.s) }
                MBPillToggle(selection: $range, items: HomeProfitRange.allCases, title: { $0.title },
                             identifier: { "profit-range-" + $0.rawValue }, label: "Profit period")
                    .fixedSize()
                    .dynamicTypeSize(...DynamicTypeSize.accessibility1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, MB.Space.xs)
        .overlay(alignment: .top) { Rectangle().fill(look.line).frame(height: 1) }
        .overlay(alignment: .bottom) { Rectangle().fill(look.line).frame(height: 1) }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("home-profit")
    }
}

struct HomeCompanyTile: View, Equatable {
    enum Flash: Equatable { case gain, loss }

    let summary: CompanyCardSummary
    let first: Bool
    var flash: Flash? = nil
    @Environment(GameStore.self) private var store
    @Environment(\.dynamicTypeSize) private var type

    nonisolated static func == (a: HomeCompanyTile, b: HomeCompanyTile) -> Bool {
        a.summary == b.summary && a.first == b.first && a.flash == b.flash
    }

    private func flashColor(_ colours: CompanyLook) -> Color? {
        switch flash {
        case .gain?: return colours.gain
        case .loss?: return colours.loss
        case nil: return nil
        }
    }

    private var width: CGFloat { type.isAccessibilitySize ? 248 : 188 }

    var body: some View {
        let colours: CompanyLook = CompanyLook.of(hue: summary.hue, tradeID: summary.identity.tradeID)
        return Button {
            MBHaptics.play(.tick)
            store.push(.company(summary.id))
        } label: {
            VStack(alignment: .leading, spacing: 0) {
                banner(colours)
                words(colours)
            }
            .background(colours.bottom)
            .clipShape(RoundedRectangle(cornerRadius: MB.Radius.stage, style: .continuous))
            .mbEdgeFlash(flashColor(colours), radius: MB.Radius.stage)
            .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
        .foundingArrival(companyID: summary.id)
        .coachAnchor(.homeCompany, enabled: first)
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel([summary.name, summary.kindLine, summary.statusText, summary.identity.standing.word, summary.weekSpoken, recentLine, summary.customers, summary.reason, summary.payback].filter { !$0.isEmpty }.joined(separator: ", "))
        .accessibilityHint("Opens the business")
        .accessibilityIdentifier("home-company-\(summary.id)")
    }

    private func banner(_ colours: CompanyLook) -> some View {
        colours.top
            .frame(width: width, height: 88)
            .overlay { CompanyBackdrop(backdropID: summary.backdropID, tradeID: summary.identity.tradeID) }
            .clipped()
            .overlay(alignment: .bottomLeading) {
                LogoTile(logoID: summary.logoID, tradeID: summary.identity.tradeID, hue: summary.hue, mark: summary.styleMark, size: 34)
                    .padding(MB.Space.s)
            }
            .overlay(alignment: .bottomTrailing) {
                HStack(spacing: -MB.Space.xs) {
                    ForEach(Array(summary.faces.enumerated()), id: \.offset) { (_: Int, face: String) in
                        MBPortrait(face: .face(face), mood: nil, size: .s, label: "", ring: .none)
                    }
                }
                .padding(MB.Space.s)
            }
            .accessibilityHidden(true)
    }

    private func tint(_ value: Double, _ colours: CompanyLook) -> Color {
        abs(value) < 0.5 ? colours.soft : (value > 0 ? colours.gain : colours.loss)
    }

    private func words(_ colours: CompanyLook) -> some View {
        let shown: Double = summary.today ?? summary.weekProfit
        return VStack(alignment: .leading, spacing: MB.Space.xxs) {
            Text(summary.name).mbText(.name, color: colours.ink).lineLimit(type.isAccessibilitySize ? 3 : 1).minimumScaleFactor(0.8).fixedSize(horizontal: false, vertical: true)
            HStack(alignment: .firstTextBaseline, spacing: MB.Space.xs) {
                Text(summary.currency.change(shown, compact: true)).mbText(.rowFigure, color: tint(shown, colours)).lineLimit(1).minimumScaleFactor(0.6)
                    .contentTransition(.numericText(value: shown))
                Text(summary.today == nil ? "last 7 days" : "today").mbText(.micro, color: colours.soft).lineLimit(1).minimumScaleFactor(0.7)
            }
            recent(colours)
            Text(summary.customers.isEmpty ? (summary.isOpen ? "No customers counted yet" : summary.statusText) : summary.customers)
                .mbText(.caption, color: colours.ink).lineLimit(type.isAccessibilitySize ? 3 : 1).minimumScaleFactor(0.7)
            Text(summary.reason).mbText(.micro, color: colours.soft).lineLimit(type.isAccessibilitySize ? 4 : 2, reservesSpace: true).multilineTextAlignment(.leading)
            if !summary.payback.isEmpty {
                Text(summary.payback).mbText(.micro, color: colours.ink).lineLimit(type.isAccessibilitySize ? 4 : 2).multilineTextAlignment(.leading)
                    .accessibilityIdentifier("home-company-payback-\(summary.id)")
            }
        }
        .padding(.horizontal, MB.Space.m)
        .padding(.vertical, MB.Space.snug)
        .frame(width: width, alignment: .leading)
    }

    private var recentTotal: Double { summary.recentDays.reduce(0, +) }

    private var recentLine: String {
        guard summary.recentDays.count >= 2 else { return "" }
        return summary.currency.change(recentTotal, compact: true) + " in the last \(summary.recentDays.count) days"
    }

    @ViewBuilder private func recent(_ colours: CompanyLook) -> some View {
        if summary.recentDays.count >= 2 {
            MBSparkline(points: summary.recentDays, tone: recentTotal >= 0 ? .gain : .loss)
            Text(recentLine).mbText(.micro, color: tint(recentTotal, colours)).lineLimit(1).minimumScaleFactor(0.7)
        }
    }
}

struct HomeCompaniesSection: View, Equatable {
    let rows: [CompanyCardSummary]
    let total: Int
    let canStart: Bool
    let look: PlayerLook
    let flashes: [Int: HomeCompanyTile.Flash]
    var groupName: String = ""
    let showAll: () -> Void
    @Environment(GameStore.self) private var store
    @Environment(\.dynamicTypeSize) private var type

    nonisolated static func == (a: HomeCompaniesSection, b: HomeCompaniesSection) -> Bool {
        a.rows == b.rows && a.total == b.total && a.canStart == b.canStart && a.look == b.look && a.flashes == b.flashes && a.groupName == b.groupName
    }

    var body: some View {
        if rows.isEmpty {
            StartCompanyCard()
        } else {
            VStack(alignment: .leading, spacing: MB.Space.s) {
                if !groupName.isEmpty {
                    Text(groupName).mbText(.cardTitle, color: look.ink).fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityIdentifier("home-group-name")
                }
                ScrollView(.horizontal) {
                    HStack(alignment: .top, spacing: MB.Space.m) {
                        ForEach(Array(rows.enumerated()), id: \.element.id) { (index: Int, c: CompanyCardSummary) in
                            HomeCompanyTile(summary: c, first: index == 0, flash: flashes[c.id])
                        }
                        if canStart { startTile }
                    }
                    .padding(.horizontal, MB.Space.page)
                    .transaction(value: rows.map(\.id)) { (t: inout Transaction) in t.animation = nil }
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
            .frame(width: type.isAccessibilitySize ? 200 : 110)
            .frame(minHeight: 160, maxHeight: .infinity)
            .background(RoundedRectangle(cornerRadius: MB.Radius.stage, style: .continuous).fill(look.tile))
            .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
        .accessibilityIdentifier("home-new-company")
    }
}

struct HomeWaitingCard: View {
    let summary: HomeWaitingSummary
    let look: PlayerLook
    @Environment(GameStore.self) private var store

    var body: some View {
        Button {
            MBHaptics.play(.tick)
            open()
        } label: {
            HStack(spacing: MB.Space.s) {
                MBBadge(count: summary.count).accessibilityHidden(true)
                Text(summary.title).mbText(.name, color: look.ink).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: MB.Space.s)
                MBIconView(.chevron, size: 14, color: look.soft)
            }
            .padding(.horizontal, MB.Space.m)
            .padding(.vertical, MB.Space.s)
            .frame(maxWidth: .infinity, minHeight: MB.Space.touch)
            .background(RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous).fill(look.tile))
            .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
        .accessibilityHint(summary.onlyJobs ? "Opens the team" : "Opens your inbox")
        .accessibilityIdentifier("home-decisions")
    }

    private func open() {
        if summary.onlyJobs {
            store.openHiring()
        } else if let id = summary.messageID, summary.count == 1 {
            store.openMessage(id)
        } else {
            store.openApp(.inbox)
        }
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
