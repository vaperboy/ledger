import SwiftUI
import GameCore
import Countries
import Businesses
import Simulation

enum HomePart: String, CaseIterable, Identifiable, Sendable {
    case shortcuts, profit, businesses, today, goal, season, offer

    var id: String { rawValue }
}

extension HomeSummary {
    var parts: [HomePart] {
        let starting: Bool = firstSteps?.asksForFirstBusiness == true
        return HomePart.allCases.filter { (part: HomePart) -> Bool in
            switch part {
            case .shortcuts, .offer: return true
            case .businesses: return !companies.isEmpty || !starting
            case .today: return !today.lines.isEmpty && !starting
            case .profit: return !starting
            case .goal: return goal != nil && !starting
            case .season: return season != nil && !starting
            }
        }
    }
}

struct HomeTodaySummary: Equatable, Sendable {
    enum Kind: String, Sendable { case trading, weather, delivery }

    struct Line: Equatable, Sendable, Identifiable {
        var kind: Kind
        var title: String
        var detail: String
        var tone: Int = 0
        var icon: MBIcon
        var companyID: Int = 0
        var id: String { kind.rawValue }
    }

    var lines: [Line] = []
    var cashIn: Double = 0
    var cashOut: Double = 0
    var bankDate: String = ""

    static let shownDeliveries = 3

    static func make(_ e: GameEngine) -> HomeTodaySummary {
        let moved: (moneyIn: Double, moneyOut: Double) = money(e)
        return HomeTodaySummary(lines: [trading(e), delivery(e), weather(e)].compactMap { (line: Line?) -> Line? in line },
                                cashIn: moved.moneyIn, cashOut: moved.moneyOut, bankDate: bankDate(e))
    }

    private static func newestBankLine(_ e: GameEngine) -> StatementLine? {
        e.state.statement.max { (a: StatementLine, b: StatementLine) -> Bool in a.week * 7 + a.day < b.week * 7 + b.day }
    }

    static func bankDate(_ e: GameEngine) -> String {
        guard let line = newestBankLine(e) else { return "" }
        return HomeDateSight.dayMonth(GameCalendar.dateString(week: line.week, dayOffset: line.day))
    }

    static func money(_ e: GameEngine) -> (moneyIn: Double, moneyOut: Double) {
        guard let newest = newestBankLine(e) else { return (0, 0) }
        let latest: Int = newest.week * 7 + newest.day
        var inflow: Double = 0
        var outflow: Double = 0
        for l in e.state.statement where l.week * 7 + l.day == latest {
            if l.amount > 0 { inflow += l.amount } else { outflow -= l.amount }
        }
        return (inflow, outflow)
    }

    static func trading(_ e: GameEngine) -> Line? {
        let days: [Double] = e.recentDayProfits
        guard let last = days.last else { return nil }
        let currency: Currency = e.homeCurrency
        var detail: String = "Across your businesses"
        if days.count > 1 {
            let change: Double = last - days[days.count - 2]
            detail = abs(change) < 0.5 ? "The same as the day before"
                : currency.amount(abs(change)) + (change > 0 ? " better than" : " worse than") + " the day before"
            if abs(change) >= 0.5, let mover = mover(e, up: change > 0) { detail += ", mostly " + mover }
        }
        return Line(kind: .trading, title: tradingTitle(last, amount: currency.amount(abs(last))), detail: detail,
                    tone: last > 0.5 ? 1 : (last < -0.5 ? -1 : 0), icon: last < -0.5 ? .chartDown : .chartUp)
    }

    static func mover(_ e: GameEngine, up: Bool) -> String? {
        let open: [Company] = e.state.liveCompanies.filter { (co: Company) -> Bool in co.status == .open }
        guard open.count > 1 else { return nil }
        let moves: [(name: String, change: Double)] = open.compactMap { (co: Company) -> (name: String, change: Double)? in
            let days: [Double] = e.companyDayProfits(companyID: co.id)
            guard days.count > 1 else { return nil }
            let change: Double = days[days.count - 1] - days[days.count - 2]
            guard up ? change >= 0.5 : change <= -0.5 else { return nil }
            return (name: co.name, change: abs(change))
        }
        return moves.max { $0.change < $1.change }?.name
    }

    static func tradingTitle(_ profit: Double, amount: String) -> String {
        if abs(profit) < 0.5 { return "Yesterday you broke even" }
        return (profit > 0 ? "Yesterday you made " : "Yesterday you lost ") + amount
    }

    static func listed(_ words: [String]) -> String {
        guard words.count > 1, let last = words.last else { return words.first ?? "" }
        return words.dropLast().joined(separator: ", ") + " and " + last
    }

    static func deliveryText(_ groups: [(company: String, goods: [String])]) -> String {
        var room: Int = shownDeliveries
        var hidden: Int = 0
        var parts: [String] = []
        for group in groups {
            let shown: [String] = Array(group.goods.prefix(room))
            room -= shown.count
            hidden += group.goods.count - shown.count
            if !shown.isEmpty { parts.append(listed(shown) + " for " + group.company) }
        }
        return parts.joined(separator: "; ") + (hidden > 0 ? " and \(hidden) more" : "")
    }

    static func delivery(_ e: GameEngine) -> Line? {
        var groups: [(company: String, goods: [String])] = []
        var first: Int = 0
        for co in e.state.liveCompanies where co.status == .open {
            let goods: [String] = e.supplierGoods(companyID: co.id).filter { $0.inTransit > 0 }
                .map { "\($0.inTransit.formatted()) \($0.name.lowercased())" }
            guard !goods.isEmpty else { continue }
            groups.append((company: co.name, goods: goods))
            if first == 0 { first = co.id }
        }
        guard !groups.isEmpty else { return nil }
        return Line(kind: .delivery, title: "On the way", detail: deliveryText(groups), icon: .truck, companyID: first)
    }

    static func weather(_ e: GameEngine) -> Line? {
        guard Gates.isOpen(.weather, e.state, data: e.data) else { return nil }
        let code: String = e.state.homeCountryCode
        let now = e.weatherForecast(countryCode: code).now
        let title: String = WeatherText.word(now.kind) + ", " + WeatherText.deg(now.temperature) + " in " + WeatherCity.name(e, code)
        var detail: String = "Usual trade for your businesses"
        var tone: Int = 0
        for co in e.state.liveCompanies where co.status == .open {
            guard let line = e.weatherLine(companyID: co.id), abs(line.weather - 1) >= 0.03 else { continue }
            detail = co.name + ": customers " + WeatherText.pct(line.weather) + " from the weather"
            tone = line.weather > 1 ? 1 : -1
            break
        }
        let icon: MBIcon = WeatherText.icon(now.kind)
        return Line(kind: .weather, title: title, detail: detail, tone: tone, icon: icon)
    }
}

struct HomeGoalSummary: Equatable, Sendable {
    var title: String
    var progress: String
    var fraction: Double
    var ready: Bool
    var xp: Int
    var gold: Int
    var entry: PlayMissions.Entry

    var heading: String { (ready ? "Goal done: " : "Next goal: ") + title }

    var reward: String { gold > 0 ? "+\(gold) gold and \(xp) XP" : "+\(xp) XP" }

    var detail: String { ready ? reward : progress + ", " + reward }

    static func pick(_ entries: [PlayMissions.Entry]) -> PlayMissions.Entry? {
        let open: [PlayMissions.Entry] = entries.filter { (m: PlayMissions.Entry) -> Bool in !m.claimed }
        return open.first { (m: PlayMissions.Entry) -> Bool in m.ready }
            ?? open.max { (a: PlayMissions.Entry, b: PlayMissions.Entry) -> Bool in a.fraction < b.fraction }
    }

    static func make(_ e: GameEngine) -> HomeGoalSummary? {
        guard let m = pick(e.missionEntries(.day)) ?? pick(e.missionEntries(.week)) else { return nil }
        let currency: Currency = e.homeCurrency
        let words: String = MissionCardSummary.words(progress: m.progress, target: m.target, money: m.money) { (v: Double) -> String in currency.amount(v) }
        return HomeGoalSummary(title: m.title, progress: words, fraction: m.fraction, ready: m.ready, xp: m.xp, gold: m.gold, entry: m)
    }
}

struct HomeSeasonSummary: Equatable, Sendable {
    var number: Int
    var tier: Int
    var tiers: Int
    var fraction: Double
    var daysLeft: Int
    var nextTier: Int
    var nextID: String
    var nextTitle: String
    var nextKind: String = ""

    var detail: String {
        let days: String = RealTimeWords.daysLeft(daysLeft)
        guard !nextTitle.isEmpty else { return days }
        let named: Bool = nextKind.isEmpty || nextTitle.localizedCaseInsensitiveContains(nextKind)
        return "Next reward: " + nextTitle + (named ? "" : " " + nextKind.lowercased()) + ". " + days
    }

    static func kindWords(_ reward: SeasonReward) -> String {
        switch reward.kind {
        case .gold, .box, .xp: return ""
        default: return reward.kindLabel
        }
    }

    static func make(_ pass: SeasonPass, today: Int) -> HomeSeasonSummary? {
        let left: Int = pass.daysLeft(today: today)
        guard left > 0 else { return nil }
        var nextTier: Int = 0
        var next: SeasonReward?
        var tier: Int = pass.tier + 1
        while next == nil && tier <= SeasonPass.tierCount {
            if let reward = pass.reward(.free, tier: tier) ?? pass.reward(.premium, tier: tier) {
                next = reward
                nextTier = tier
            }
            tier += 1
        }
        let fraction: Double = pass.isComplete ? 1 : (Double(pass.tier) + pass.tierProgress) / Double(SeasonPass.tierCount)
        return HomeSeasonSummary(number: pass.seasonNumber, tier: pass.tier, tiers: SeasonPass.tierCount, fraction: min(1, max(0, fraction)),
                                 daysLeft: left, nextTier: nextTier, nextID: next?.id ?? "", nextTitle: next?.title ?? "",
                                 nextKind: next.map { (r: SeasonReward) -> String in kindWords(r) } ?? "")
    }
}

struct HomeTodayCard: View {
    let summary: HomeTodaySummary
    let look: PlayerLook
    @Environment(GameStore.self) private var store
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Today").mbText(.cardTitle, color: look.ink).accessibilityAddTraits(.isHeader)
                .padding(.bottom, MB.Space.xs)
            if summary.cashIn > 0 || summary.cashOut > 0 { money }
            ForEach(Array(summary.lines.enumerated()), id: \.element.id) { (i: Int, line: HomeTodaySummary.Line) in
                if i > 0 { Rectangle().fill(look.line).frame(height: 1) }
                row(line)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("home-today")
    }

    private var money: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Bank, " + summary.bankDate).mbText(.caption, color: look.soft).lineLimit(1)
            HStack(spacing: MB.Space.s) {
                figure("Paid in", summary.cashIn, look.gain, id: "home-money-in")
                figure("Paid out", summary.cashOut, look.loss, id: "home-money-out")
            }
        }
        .padding(.bottom, MB.Space.xs)
    }

    @ViewBuilder private func figure(_ title: String, _ value: Double, _ tint: Color, id: String) -> some View {
        if let currency = store.engine?.homeCurrency {
            Button {
                MBHaptics.play(.tick)
                store.openApp(.bank)
            } label: {
                VStack(alignment: .leading, spacing: 0) {
                    Text(title).mbText(.caption, color: look.soft).lineLimit(1).minimumScaleFactor(0.7)
                    MBRollingFigure(value: value, currency: currency, role: .rowFigure, tint: tint, start: .zero)
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                }
                .frame(maxWidth: .infinity, minHeight: MB.Space.touch, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(MBPressStyle())
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(title + " " + currency.amount(value))
            .accessibilityHint("Opens the bank")
            .accessibilityIdentifier(id)
        }
    }

    private func row(_ line: HomeTodaySummary.Line) -> some View {
        Button {
            MBHaptics.play(.tick)
            open(line)
        } label: {
            HStack(spacing: MB.Space.m) {
                MBIconView(line.icon, size: MB.Icon.m, color: line.tone > 0 ? look.gain : (line.tone < 0 ? look.loss : look.second))
                    .frame(width: 36, height: 36)
                    .background(Circle().fill(look.tile))
                VStack(alignment: .leading, spacing: 0) {
                    Text(line.title).mbText(.bodyStrong, color: look.ink).lineLimit(type.isAccessibilitySize ? 4 : 2)
                    Text(line.detail).mbText(.caption, color: look.soft).lineLimit(type.isAccessibilitySize ? 4 : 2)
                }
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .padding(.vertical, MB.Space.s)
            .frame(minHeight: MB.Space.touch)
            .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("home-today-" + line.kind.rawValue)
    }

    private func open(_ line: HomeTodaySummary.Line) {
        switch line.kind {
        case .trading: store.openApp(.profile, request: .stats)
        case .weather: store.openApp(.inbox, tab: .news)
        case .delivery: store.push(.company(line.companyID))
        }
    }
}

private struct HomeRewardRow<Trailing: View>: View {
    let look: PlayerLook
    let title: String
    let detail: String
    var mark: ClockMark? = nil
    let fraction: Double
    let reward: Unlockable?
    let identifier: String
    let action: () -> Void
    @ViewBuilder let trailing: () -> Trailing
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        HStack(spacing: MB.Space.s) {
            Button {
                MBHaptics.play(.tick)
                action()
            } label: {
                HStack(spacing: MB.Space.m) {
                    picture.accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: MB.Space.xxs) {
                        Text(title).mbText(.bodyStrong, color: look.ink).lineLimit(type.isAccessibilitySize ? 4 : 2)
                        HStack(alignment: .firstTextBaseline, spacing: MB.Space.xs) {
                            if let mark { ClockMarkView(mark: mark, color: look.soft) }
                            Text(detail).mbText(.caption, color: look.soft).lineLimit(type.isAccessibilitySize ? 4 : 2)
                        }
                        MBProgressBar(fraction: fraction, tint: look.accent, height: 4)
                    }
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                }
                .frame(minHeight: MB.Space.touch)
                .contentShape(Rectangle())
            }
            .buttonStyle(MBPressStyle())
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier(identifier)
            trailing()
        }
        .padding(.horizontal, MB.Space.m)
        .padding(.vertical, MB.Space.s)
        .background(RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous).fill(look.tile))
        .accessibilityElement(children: .contain)
    }

    private var picture: some View {
        Group {
            if let reward {
                RewardPicture(item: reward, size: MB.Space.row - MB.Space.s)
            } else {
                MBIconView(.trophy, size: MB.Icon.l, color: look.accent)
            }
        }
        .frame(width: MB.Space.touch, height: MB.Space.touch)
        .background(RoundedRectangle(cornerRadius: MB.Radius.well, style: .continuous).fill(look.tile))
    }
}

struct HomeGoalCard: View {
    let summary: HomeGoalSummary
    let look: PlayerLook
    @Environment(GameStore.self) private var store

    var body: some View {
        HomeRewardRow(look: look, title: summary.heading, detail: summary.detail, fraction: summary.fraction,
                      reward: summary.gold > 0 ? .gold(summary.gold) : .xp(summary.xp), identifier: "home-next-goal",
                      action: { store.openGoals(tab: .missions) }) {
            if summary.ready {
                Button("Claim") { claim() }
                    .buttonStyle(MBPrimaryButtonStyle(size: .compact))
                    .fixedSize()
                    .accessibilityLabel("Claim " + summary.title)
                    .accessibilityIdentifier("home-goal-claim")
            }
        }
    }

    private func claim() {
        guard store.claimMission(summary.entry) != nil else { return }
        store.tell("Reward claimed", summary.reward, tone: "good")
    }
}

struct HomeSeasonCard: View {
    let summary: HomeSeasonSummary
    let look: PlayerLook
    @Environment(GameStore.self) private var store

    var body: some View {
        HomeRewardRow(look: look, title: "Season \(summary.number), step \(summary.tier) of \(summary.tiers)", detail: summary.detail, mark: .real,
                      fraction: summary.fraction, reward: LookKit.item(summary.nextID).map { (r: SeasonReward) -> Unlockable in Unlockable(r) },
                      identifier: "home-season", action: { store.openGoals(tab: .pass) }) {
            EmptyView()
        }
    }
}
