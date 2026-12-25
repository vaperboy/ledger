import SwiftUI
import Countries
import Simulation

struct HomeDateSight: Equatable {
    var text: String
    var seen: Bool

    static func words(_ e: GameEngine) -> String { dayMonth(e.date) }

    static func dayMonth(_ date: String) -> String { date.split(separator: " ").prefix(2).joined(separator: " ") }

    static func now(engine: GameEngine?, header: String, covered: Bool) -> HomeDateSight {
        HomeDateSight(text: engine.map { (e: GameEngine) -> String in words(e) } ?? header, seen: !covered)
    }

    func rolls(over shown: String) -> String? {
        guard !text.isEmpty, text != shown, seen || shown.isEmpty else { return nil }
        return text
    }
}

struct HomeNetWorth: View {
    let summary: MBGlossCardSummary
    var frame: (CGRect) -> Void = { (_: CGRect) in }
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(summary.label).mbText(.body, color: .white)
            Text(summary.currency.amount(summary.amount))
                .font(MBFont.custom(size: 46, weight: 400, figure: true, relativeTo: .largeTitle, type: type))
                .foregroundStyle(LookTone.white.color)
                .contentTransition(.numericText())
                .lineLimit(1)
                .minimumScaleFactor(0.4)
            if let change = summary.change, summary.changeDays > 0 {
                Text(ChangeWords.worth(summary.currency.amount(abs(change)), amount: change, days: summary.changeDays))
                    .mbText(.body, color: .white)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbPictureText()
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { frame($0) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(summary.spoken)
        .accessibilityIdentifier("home-networth")
    }
}

struct HomeTopBar: View {
    let header: HomeHeaderSummary
    let waiting: Int
    let openBell: () -> Void
    @Environment(GameStore.self) private var store
    @Environment(\.dynamicTypeSize) private var type
    @State private var rolledDate = ""
    private let session = StoreSession.shared

    private static let circle = LookTone.scrimColour.color.opacity(0.55)

    private var date: String { rolledDate.isEmpty ? dateSight.text : rolledDate }

    private var dateSight: HomeDateSight {
        let filming: Bool = store.dayCover != nil
        let reporting: Bool = store.dayReport != nil
        return HomeDateSight.now(engine: store.engine, header: header.dateText, covered: filming || reporting)
    }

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
                HStack(spacing: MB.Space.xs) {
                    profile
                    Spacer(minLength: MB.Space.xxs)
                    trailing
                }
            }
        }
        .foregroundStyle(LookTone.white.color)
        .padding(.horizontal, MB.Space.page)
        .padding(.vertical, MB.Space.xxs)
        .task(id: dateSight) {
            guard let next = dateSight.rolls(over: rolledDate) else { return }
            if !rolledDate.isEmpty {
                await MBMotion.sleep(0.45)
                guard !Task.isCancelled else { return }
            }
            withAnimation(MBMotion.roll) { rolledDate = next }
        }
    }

    private var profile: some View {
        Button {
            MBHaptics.play(.tick)
            store.openProfile()
        } label: {
            HStack(spacing: MB.Space.s) {
                AvatarHead(look: ProfileLocal.shared.avatar, size: MB.Space.touch)
                    .overlay {
                        Circle().inset(by: -MB.Space.xxs).stroke(LookTone.white.color.opacity(0.2), lineWidth: 2)
                        Circle().inset(by: -MB.Space.xxs)
                            .trim(from: 0, to: min(max(header.levelProgress, 0), 1))
                            .stroke(LookTone.white.color, style: StrokeStyle(lineWidth: 2, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                    }
                    .padding(MB.Space.xxs)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 0) {
                    Text(header.name).mbText(.name, color: .white).lineLimit(type.isAccessibilitySize ? 3 : 1).minimumScaleFactor(0.6)
                    Text("Level \(header.level), \(date)")
                        .mbText(.caption, color: .white)
                        .lineLimit(type.isAccessibilitySize ? 3 : 2)
                        .minimumScaleFactor(0.7)
                        .contentTransition(.numericText())
                }
            }
            .frame(maxWidth: .infinity, minHeight: MB.Space.touch, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
        .layoutPriority(1)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(header.name), level \(header.level), \(store.engine.map { (e: GameEngine) -> String in e.longDate } ?? date)")
        .accessibilityHint("Opens your profile")
        .accessibilityIdentifier("home-profile")
    }

    @ViewBuilder private var trailing: some View {
        if OnlineLink.shared.quality == .offline || OnlineLink.shared.quality == .reconnecting {
            MBLinkMark()
        }
        Button {
            MBHaptics.play(.tick)
            StoreFocus.shared.target = "store-gold"
            store.openStore()
        } label: {
            HStack(spacing: MB.Space.xs) {
                MBCoin(size: 20)
                Text(session.gold.whole).mbText(.rowFigure, color: MB.brass).lineLimit(1).minimumScaleFactor(0.6)
            }
            .frame(minHeight: MB.Space.touch)
            .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
        .accessibilityLabel("\(session.gold) gold")
        .accessibilityHint("Opens the gold shop")
        .accessibilityIdentifier("home-gold")
        round(.edit, "Change look", "home-look") {
            WardrobeFocus.shared.part = .appLook
            store.push(.customise)
        }
        round(.bell, "Inbox", "home-bell", action: openBell)
        .overlay(alignment: .topTrailing) {
            if waiting > 0 { MBBadge(count: waiting).mbCornerPin(4).allowsHitTesting(false).accessibilityHidden(true) }
        }
        .accessibilityValue(waiting > 0 ? "\(waiting) waiting for you" : "")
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
    @Environment(\.mbMotion) private var motion
    @Environment(OnlineSession.self) private var online: OnlineSession?
    @State private var more = false
    @State private var feedback: FeedbackModel?
    private let access = FeedbackAccess.shared

    var body: some View {
        VStack(spacing: MB.Space.s) {
            HStack(alignment: .top, spacing: MB.Space.s) {
                item(.bank, "Bank", id: "home-bank") { store.openApp(.bank) }
                item(.chartUp, "Invest", id: "home-market", locked: !store.appOpen(.market)) { store.openApp(.market) }
                item(.trophy, "Goals", id: "home-goals", badge: goals.ready) { openGoals() }
                item(more ? .chevron : .grid, more ? "Less" : "More", id: "home-more", turn: more ? -90 : 0) {
                    withAnimation(motion.reduceMotion ? MBMotion.fade : MBMotion.enter) { more.toggle() }
                }
            }
            if more {
                HStack(alignment: .top, spacing: MB.Space.s) {
                    item(.stats, "Records", id: "home-records") { store.openApp(.profile, request: .stats) }
                    if let online, access.canSend {
                        item(.feedback, "Feedback", id: "home-feedback") {
                            feedback = FeedbackModel(service: online.service, device: FeedbackDevice.current(),
                                                     screenshot: FeedbackScreenMemory.shared.take(), place: "Home")
                        }
                    }
                }
                .transition(.opacity)
            }
        }
        .mbFeedbackHost($feedback)
        .accessibilityElement(children: .contain)
    }

    private func item(_ icon: MBIcon, _ title: String, id: String, badge: Int = 0, locked: Bool = false, turn: Double = 0, action: @escaping () -> Void) -> some View {
        Button {
            MBHaptics.play(.tick)
            action()
        } label: {
            VStack(spacing: MB.Space.xxs) {
                MBIconView(locked ? .lock : icon, size: MB.Icon.l, color: locked ? look.soft : look.second)
                    .rotationEffect(.degrees(turn))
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

struct HomeProfitRow: View {
    let summary: HomeProfitSummary
    let look: PlayerLook
    @Environment(GameStore.self) private var store
    @Environment(\.dynamicTypeSize) private var type

    static let chartHeight: CGFloat = 40

    static func line(_ summary: HomeProfitSummary) -> [Double] {
        let months: [Double] = summary.of(.month).points
        return months.count >= 2 ? months : summary.days
    }

    var body: some View {
        let month: HomeProfitSeries = summary.of(.month)
        let points: [Double] = Self.line(summary)
        let layout: AnyLayout = type.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: MB.Space.xs))
            : AnyLayout(HStackLayout(spacing: MB.Space.l))
        return Button {
            MBHaptics.play(.tick)
            store.push(.homeResults)
        } label: {
            layout {
                VStack(alignment: .leading, spacing: 0) {
                    Text("Profit this month").mbText(.caption, color: look.soft)
                    Text(summary.currency.change(month.total))
                        .mbText(.cardFigure, color: look.money(month.total))
                        .contentTransition(.numericText(value: month.total))
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                }
                .layoutPriority(1)
                if points.count >= 2 {
                    MBGlowLine(points: points, label: "Profit", spoken: month.spoken, height: Self.chartHeight)
                } else if !type.isAccessibilitySize {
                    Spacer(minLength: MB.Space.s)
                }
                if points.count < 2 { MBIconView(.chevron, size: MB.Icon.s, color: look.soft) }
            }
            .frame(maxWidth: .infinity, minHeight: MB.Space.touch, alignment: .leading)
            .padding(.vertical, MB.Space.xs)
            .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
        .overlay(alignment: .top) { Rectangle().fill(look.line).frame(height: 1) }
        .overlay(alignment: .bottom) { Rectangle().fill(look.line).frame(height: 1) }
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel("Profit this month, " + summary.currency.change(month.total))
        .accessibilityHint("Opens the results")
        .accessibilityIdentifier("home-results")
    }
}

struct HomeCompanyTile: View, Equatable {
    enum Flash: Equatable { case gain, loss }

    let summary: CompanyCardSummary
    let first: Bool
    let look: PlayerLook
    var flash: Flash? = nil
    @Environment(GameStore.self) private var store
    @Environment(\.dynamicTypeSize) private var type

    nonisolated static func == (a: HomeCompanyTile, b: HomeCompanyTile) -> Bool {
        a.summary == b.summary && a.first == b.first && a.look == b.look && a.flash == b.flash
    }

    private var line: String { summary.payback.isEmpty || summary.reason.hasPrefix("Order ") || summary.reason.contains(" to order ") ? summary.reason : summary.payback }

    private var width: CGFloat { type.isAccessibilitySize ? 248 : 168 }

    private func flashColor(_ colours: CompanyLook) -> Color? {
        switch flash {
        case .gain?: return colours.gain
        case .loss?: return colours.loss
        case nil: return nil
        }
    }

    var body: some View {
        let colours: CompanyLook = CompanyLook.of(hue: summary.hue, tradeID: summary.identity.tradeID)
        return Button {
            MBHaptics.play(.tick)
            store.push(.company(summary.id))
        } label: {
            VStack(alignment: .leading, spacing: 0) {
                banner(colours)
                words
            }
            .frame(width: width)
            .frame(maxHeight: .infinity, alignment: .top)
            .background(look.tile)
            .clipShape(RoundedRectangle(cornerRadius: MB.Radius.stage, style: .continuous))
            .mbEdgeFlash(flashColor(colours), radius: MB.Radius.stage)
            .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
        .foundingArrival(companyID: summary.id)
        .coachAnchor(.homeCompany, enabled: first)
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel([summary.name, summary.kindLine, summary.statusText, summary.identity.standing.word, summary.weekSpoken, summary.reason, summary.payback].filter { !$0.isEmpty }.joined(separator: ", "))
        .accessibilityHint("Opens the business")
        .accessibilityIdentifier("home-company-\(summary.id)")
    }

    private func banner(_ colours: CompanyLook) -> some View {
        colours.top
            .frame(width: width, height: 68)
            .overlay { CompanyBackdrop(backdropID: summary.backdropID, tradeID: summary.identity.tradeID) }
            .clipped()
            .overlay { LogoTile(logoID: summary.logoID, tradeID: summary.identity.tradeID, hue: summary.hue, mark: summary.styleMark, size: 46) }
            .accessibilityHidden(true)
    }

    private var words: some View {
        let shown: Double = summary.weekProfit
        return VStack(alignment: .leading, spacing: MB.Space.xxs) {
            Text(summary.name).mbText(.name, color: look.ink).lineLimit(type.isAccessibilitySize ? 3 : 1).minimumScaleFactor(0.8)
                .fixedSize(horizontal: false, vertical: true)
            HStack(alignment: .firstTextBaseline, spacing: MB.Space.xs) {
                Text(summary.currency.change(shown, compact: true))
                    .mbText(.rowFigure, color: abs(shown) < 0.5 ? look.soft : look.money(shown))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .contentTransition(.numericText(value: shown))
                Text("7 days").mbText(.micro, color: look.soft).lineLimit(1).minimumScaleFactor(0.7)
            }
            Text(line).mbText(.micro, color: look.ink).lineLimit(type.isAccessibilitySize ? 4 : 2)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier(line == summary.reason ? "home-company-line-\(summary.id)" : "home-company-payback-\(summary.id)")
        }
        .padding(.horizontal, MB.Space.m)
        .padding(.vertical, MB.Space.xs)
        .frame(width: width, alignment: .leading)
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
    @Environment(\.dynamicTypeSize) private var type

    nonisolated static func == (a: HomeCompaniesSection, b: HomeCompaniesSection) -> Bool {
        a.rows == b.rows && a.total == b.total && a.canStart == b.canStart && a.look == b.look && a.flashes == b.flashes
    }

    var body: some View {
        if !rows.isEmpty {
            ScrollView(.horizontal) {
                HStack(alignment: .top, spacing: MB.Space.m) {
                    ForEach(Array(rows.enumerated()), id: \.element.id) { (index: Int, c: CompanyCardSummary) in
                        HomeCompanyTile(summary: c, first: index == 0, look: look, flash: flashes[c.id])
                    }
                    if total > rows.count {
                        endTile("See all \(total) businesses", icon: .grid, id: "show-all-companies", action: showAll)
                    }
                    if canStart {
                        endTile("Start a business", icon: .plus, id: "home-new-company") { store.push(.newCompany) }
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, MB.Space.page)
                .transaction(value: rows.map(\.id)) { (t: inout Transaction) in t.animation = nil }
            }
            .scrollIndicators(.hidden)
            .padding(.horizontal, -MB.Space.page)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("home-companies-box")
        }
    }

    private func endTile(_ title: String, icon: MBIcon, id: String, action: @escaping () -> Void) -> some View {
        Button {
            MBHaptics.play(.tick)
            action()
        } label: {
            VStack(spacing: MB.Space.s) {
                MBIconView(icon, size: MB.Icon.l, color: look.ink)
                Text(title).mbText(.caption, color: look.ink).multilineTextAlignment(.center)
            }
            .padding(MB.Space.s)
            .frame(width: type.isAccessibilitySize ? 200 : 110)
            .frame(maxHeight: .infinity)
            .background(RoundedRectangle(cornerRadius: MB.Radius.stage, style: .continuous).fill(look.tile))
            .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
        .accessibilityIdentifier(id)
    }
}
