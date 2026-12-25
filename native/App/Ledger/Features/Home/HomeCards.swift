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

struct HomeDateLine: View {
    let header: HomeHeaderSummary
    let color: Color
    @Environment(GameStore.self) private var store
    @Environment(\.dynamicTypeSize) private var type
    @State private var rolledDate = ""

    private var dateSight: HomeDateSight {
        let filming: Bool = store.dayCover != nil
        let reporting: Bool = store.dayReport != nil
        return HomeDateSight(text: store.engine.map { (e: GameEngine) -> String in e.longDate } ?? header.dateText, seen: !(filming || reporting))
    }

    var body: some View {
        HStack(spacing: MB.Space.s) {
            if let flag = store.engine?.homeCountry.flag {
                Text(flag).mbText(.body, color: color).accessibilityHidden(true)
            }
            Text(rolledDate.isEmpty ? dateSight.text : rolledDate)
                .mbText(.body, color: color)
                .lineLimit(type.isAccessibilitySize ? 3 : 1)
                .minimumScaleFactor(0.7)
                .contentTransition(.numericText())
        }
        .task(id: dateSight) {
            guard let next = dateSight.rolls(over: rolledDate) else { return }
            if !rolledDate.isEmpty {
                await MBMotion.sleep(0.45)
                guard !Task.isCancelled else { return }
            }
            withAnimation(MBMotion.roll) { rolledDate = next }
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("home-date")
    }
}

struct HomeWeekHeadline: View {
    let week: HomeWeekSummary
    let look: PlayerLook
    @Environment(GameStore.self) private var store
    @Environment(\.dynamicTypeSize) private var type

    static func totalWords(_ money: String) -> String { money + " in all, last 7 days" }

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.xxs) {
            Text(week.headline).mbText(.momentTitle, color: look.ink)
                .lineLimit(type.isAccessibilitySize ? 4 : 2)
                .minimumScaleFactor(0.8)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("home-headline")
            if week.started {
                let layout: AnyLayout = type.isAccessibilitySize
                    ? AnyLayout(VStackLayout(alignment: .leading, spacing: MB.Space.xs))
                    : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: MB.Space.s))
                layout {
                    Text(Self.totalWords(week.currency.change(week.total))).mbText(.body, color: look.money(week.total))
                        .fixedSize(horizontal: false, vertical: true)
                    if !type.isAccessibilitySize { Spacer(minLength: MB.Space.s) }
                    Button {
                        MBHaptics.play(.tick)
                        store.push(.homeResults)
                    } label: {
                        Text("See results \u{203A}").mbText(.buttonS, color: look.accent)
                            .frame(minHeight: MB.Space.touch)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(MBPressStyle())
                    .accessibilityIdentifier("home-results")
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct HomeTopBar: View {
    let header: HomeHeaderSummary
    let waiting: Int
    let openBell: () -> Void
    @Environment(GameStore.self) private var store
    @Environment(\.dynamicTypeSize) private var type
    private let session = StoreSession.shared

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
        .padding(.vertical, MB.Space.xxs)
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
                    Text("Level \(header.level)").mbText(.caption, color: .white).lineLimit(1).minimumScaleFactor(0.7)
                }
            }
            .frame(maxWidth: .infinity, minHeight: MB.Space.touch, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
        .layoutPriority(1)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(header.name), level \(header.level), \(store.engine.map { (e: GameEngine) -> String in e.longDate } ?? header.dateText)")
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
        Button {
            MBHaptics.play(.tick)
            openBell()
        } label: {
            MBIconView(.bell, size: MB.Icon.m, color: .white)
                .frame(width: MB.Space.touch, height: MB.Space.touch)
                .background(Circle().fill(Self.circle))
                .contentShape(Circle())
        }
        .buttonStyle(MBScalePressStyle(scale: 0.94))
        .overlay(alignment: .topTrailing) {
            if waiting > 0 { MBBadge(count: waiting).mbCornerPin(4).allowsHitTesting(false).accessibilityHidden(true) }
        }
        .accessibilityLabel("Inbox")
        .accessibilityValue(waiting > 0 ? "\(waiting) waiting for you" : "")
        .accessibilityIdentifier("home-bell")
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
                    item(.edit, "Change look", id: "home-look") {
                        WardrobeFocus.shared.part = .appLook
                        store.push(.customise)
                    }
                    item(.stats, "Records", id: "home-records") { store.openApp(.profile, request: .stats) }
                    if let online, access.canSend {
                        item(.feedback, "Feedback", id: "home-feedback") {
                            feedback = FeedbackModel(service: online.service, device: FeedbackDevice.current(),
                                                     screenshot: FeedbackScreenMemory.shared.take(), place: "Home")
                        }
                    }
                    item(.phone, "All apps", id: "home-all-apps", locked: store.tabLockReason(.phone) != nil) { store.selectTab(.phone, resetRoot: true) }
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

    private var line: String { summary.payback.isEmpty || summary.reason.hasPrefix("Order ") || summary.reason.contains(" to order ") ? summary.reason : summary.payback }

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
            content(colours)
                .padding(.horizontal, MB.Space.m)
                .padding(.vertical, MB.Space.s)
                .frame(maxWidth: .infinity, minHeight: 68, alignment: .leading)
                .background {
                    ZStack {
                        colours.bottom
                        CompanyBackdrop(backdropID: summary.backdropID, tradeID: summary.identity.tradeID)
                        LinearGradient(colors: [LookTone.scrimColour.color.opacity(0.82), LookTone.scrimColour.color.opacity(0.55)],
                                       startPoint: .leading, endPoint: .trailing)
                    }
                    .clipped()
                    .accessibilityHidden(true)
                }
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

    private func content(_ colours: CompanyLook) -> some View {
        HStack(spacing: MB.Space.m) {
            LogoTile(logoID: summary.logoID, tradeID: summary.identity.tradeID, hue: summary.hue, mark: summary.styleMark, size: 46)
            if type.isAccessibilitySize {
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    words
                    figure(colours)
                }
                Spacer(minLength: 0)
            } else {
                words
                Spacer(minLength: MB.Space.s)
                figure(colours)
            }
        }
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: MB.Space.xxs) {
            Text(summary.name).mbText(.name, color: .white).lineLimit(type.isAccessibilitySize ? 4 : 1).minimumScaleFactor(0.8)
                .fixedSize(horizontal: false, vertical: true)
            Text(line).mbText(.caption, color: .white).lineLimit(type.isAccessibilitySize ? 4 : 2)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier(line == summary.reason ? "home-company-line-\(summary.id)" : "home-company-payback-\(summary.id)")
        }
        .multilineTextAlignment(.leading)
        .mbPictureText()
    }

    private func figure(_ colours: CompanyLook) -> some View {
        let shown: Double = summary.weekProfit
        return Text(summary.currency.change(shown))
            .mbText(.rowFigure, color: abs(shown) < 0.5 ? .white : (shown > 0 ? colours.gain : colours.loss))
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .contentTransition(.numericText(value: shown))
            .mbPictureText()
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
                header
                ForEach(Array(rows.enumerated()), id: \.element.id) { (index: Int, c: CompanyCardSummary) in
                    HomeCompanyTile(summary: c, first: index == 0, flash: flashes[c.id])
                }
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
            .transaction(value: rows.map(\.id)) { (t: inout Transaction) in t.animation = nil }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("home-companies-box")
        }
    }

    private var header: some View {
        let layout: AnyLayout = type.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: MB.Space.xxs))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: MB.Space.s))
        return layout {
            Text("Your companies").mbText(.cardTitle, color: look.ink).accessibilityAddTraits(.isHeader)
                .fixedSize(horizontal: false, vertical: true)
            Text("last 7 days").mbText(.caption, color: look.soft)
            if !type.isAccessibilitySize { Spacer(minLength: MB.Space.s) }
            if canStart {
                Button {
                    MBHaptics.play(.tick)
                    store.push(.newCompany)
                } label: {
                    Text("+ Start a business").mbText(.buttonS, color: look.accent)
                        .frame(minHeight: MB.Space.touch)
                        .contentShape(Rectangle())
                }
                .buttonStyle(MBPressStyle())
                .accessibilityIdentifier("home-new-company")
            }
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
