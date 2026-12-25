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
    enum Kind: String, Sendable { case trading, weather, delivery, news }

    struct Line: Equatable, Sendable, Identifiable {
        var kind: Kind
        var title: String
        var detail: String
        var tone: Int = 0
        var icon: MBIcon
        var companyID: Int = 0
        var id: String { kind.rawValue }
    }

    struct News: Equatable, Sendable, Identifiable {
        var id: Int
        var text: String
        var tone: Int
    }

    var lines: [Line] = []
    var cashIn: Double = 0
    var cashOut: Double = 0
    var news: [News] = []

    static let shownDeliveries = 3

    static func make(_ e: GameEngine) -> HomeTodaySummary {
        let moved: (moneyIn: Double, moneyOut: Double) = money(e)
        return HomeTodaySummary(lines: [trading(e), delivery(e), weather(e), news(e)].compactMap { (line: Line?) -> Line? in line },
                                cashIn: moved.moneyIn, cashOut: moved.moneyOut, news: earlierNews(e))
    }

    static func money(_ e: GameEngine) -> (moneyIn: Double, moneyOut: Double) {
        guard let latest: Int = e.state.statement.map({ (l: StatementLine) -> Int in l.week * 7 + l.day }).max() else { return (0, 0) }
        var inflow: Double = 0
        var outflow: Double = 0
        for l in e.state.statement where l.week * 7 + l.day == latest {
            if l.amount > 0 { inflow += l.amount } else { outflow -= l.amount }
        }
        return (inflow, outflow)
    }

    static func weekNews(_ e: GameEngine) -> [NewsItem] {
        e.news.filter { (n: NewsItem) -> Bool in n.week == e.state.week && !n.text.hasPrefix("Tip: ") }
            .sorted { (a: NewsItem, b: NewsItem) -> Bool in a.id > b.id }
    }

    static func earlierNews(_ e: GameEngine) -> [News] {
        weekNews(e).dropFirst().prefix(2).map { (n: NewsItem) -> News in News(id: n.id, text: n.text, tone: n.tone == "bad" ? -1 : (n.tone == "good" ? 1 : 0)) }
    }

    static func trading(_ e: GameEngine) -> Line? {
        let days: [Double] = e.recentDayProfits
        guard let last = days.last else { return nil }
        let currency: Currency = e.homeCurrency
        var detail: String = "Across your businesses"
        if days.count > 1 {
            let change: Double = last - days[days.count - 2]
            detail = abs(change) < 0.5 ? "The same as the day before"
                : currency.amount(abs(change)) + (change > 0 ? " more than" : " less than") + " the day before"
            if abs(change) >= 0.5, let mover = mover(e, up: change > 0) { detail += ", mostly " + mover }
        }
        return Line(kind: .trading, title: "Last day of trading " + currency.change(last), detail: detail,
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

    static func delivery(_ e: GameEngine) -> Line? {
        var goods: [String] = []
        var first: Int = 0
        for co in e.state.liveCompanies where co.status == .open {
            for row in e.supplierGoods(companyID: co.id) where row.inTransit > 0 {
                goods.append("\(row.inTransit.formatted()) \(row.name.lowercased()) for \(co.name)")
                if first == 0 { first = co.id }
            }
        }
        guard !goods.isEmpty else { return nil }
        let more: Int = goods.count - shownDeliveries
        let detail: String = goods.prefix(shownDeliveries).joined(separator: ", ") + (more > 0 ? " and \(more) more" : "")
        return Line(kind: .delivery, title: "On the way", detail: detail, icon: .truck, companyID: first)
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

    static func news(_ e: GameEngine) -> Line? {
        guard let item = weekNews(e).first else { return nil }
        return Line(kind: .news, title: item.text, detail: "In the news this week", tone: item.tone == "bad" ? -1 : (item.tone == "good" ? 1 : 0), icon: .bell)
    }
}

struct HomeGoalSummary: Equatable, Sendable {
    var title: String
    var progress: String
    var fraction: Double
    var ready: Bool
    var xp: Int
    var gold: Int

    static func pick(_ entries: [PlayMissions.Entry]) -> PlayMissions.Entry? {
        let open: [PlayMissions.Entry] = entries.filter { (m: PlayMissions.Entry) -> Bool in !m.claimed }
        return open.first { (m: PlayMissions.Entry) -> Bool in m.ready }
            ?? open.max { (a: PlayMissions.Entry, b: PlayMissions.Entry) -> Bool in a.fraction < b.fraction }
    }

    static func make(_ e: GameEngine) -> HomeGoalSummary? {
        guard let m = pick(e.missionEntries(.day)) ?? pick(e.missionEntries(.week)) else { return nil }
        let currency: Currency = e.homeCurrency
        let words: String = MissionCardSummary.words(progress: m.progress, target: m.target, money: m.money) { (v: Double) -> String in currency.amount(v) }
        return HomeGoalSummary(title: m.title, progress: m.ready ? "Reward ready" : words, fraction: m.fraction, ready: m.ready, xp: m.xp, gold: m.gold)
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
                                 daysLeft: left, nextTier: nextTier, nextID: next?.id ?? "", nextTitle: next?.title ?? "")
    }
}

struct HomeTodayCard: View {
    let summary: HomeTodaySummary
    let look: PlayerLook
    @Environment(GameStore.self) private var store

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
        HStack(spacing: MB.Space.s) {
            figure("Money in", summary.cashIn, look.gain, id: "home-money-in")
            figure("Money out", summary.cashOut, look.loss, id: "home-money-out")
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
                    MBRollingFigure(value: value, currency: currency, role: .cardFigure, tint: tint, start: .zero)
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
                    Text(line.title).mbText(.name, color: look.ink).lineLimit(3)
                    Text(line.detail).mbText(.caption, color: look.soft).lineLimit(3)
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
        case .weather, .news: store.openApp(.inbox, tab: .news)
        case .delivery: store.push(.company(line.companyID))
        }
    }
}

private struct HomeRewardRow<Picture: View>: View {
    let look: PlayerLook
    let title: String
    let detail: String
    var mark: ClockMark? = nil
    let fraction: Double
    let action: () -> Void
    @ViewBuilder let picture: () -> Picture

    var body: some View {
        Button {
            MBHaptics.play(.tick)
            action()
        } label: {
            HStack(spacing: MB.Space.m) {
                picture().frame(width: 60, height: 60)
                VStack(alignment: .leading, spacing: MB.Space.xs) {
                    Text(title).mbText(.name, color: look.ink).lineLimit(3)
                    MBProgressBar(fraction: fraction, tint: look.accent, height: 6)
                    HStack(alignment: .firstTextBaseline, spacing: MB.Space.xs) {
                        if let mark { ClockMarkView(mark: mark, color: look.soft) }
                        Text(detail).mbText(.caption, color: look.soft).lineLimit(3)
                    }
                }
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .padding(MB.Space.m)
            .background(RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous).fill(look.tile))
            .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
        .accessibilityElement(children: .combine)
    }
}

struct HomeGoalCard: View {
    let summary: HomeGoalSummary
    let look: PlayerLook
    @Environment(GameStore.self) private var store

    private var reward: String {
        summary.gold > 0 ? "+\(summary.gold) gold and \(summary.xp) XP" : "+\(summary.xp) XP"
    }

    var body: some View {
        HomeRewardRow(look: look, title: "Next goal: " + summary.title, detail: summary.progress + ", " + reward,
                      fraction: summary.fraction, action: { store.openGoals(tab: .missions) }) {
            RewardThumb(item: summary.gold > 0 ? .gold(summary.gold) : .xp(summary.xp), size: 56, opensPreview: false)
        }
        .accessibilityIdentifier("home-next-goal")
    }
}

struct HomeSeasonCard: View {
    let summary: HomeSeasonSummary
    let look: PlayerLook
    @Environment(GameStore.self) private var store

    private var detail: String {
        let days: String = RealTimeWords.daysLeft(summary.daysLeft)
        guard !summary.nextTitle.isEmpty else { return days }
        return "Step \(summary.nextTier): \(summary.nextTitle). " + days
    }

    var body: some View {
        HomeRewardRow(look: look, title: "Season \(summary.number), step \(summary.tier) of \(summary.tiers)", detail: detail, mark: .real,
                      fraction: summary.fraction, action: { store.openGoals(tab: .pass) }) {
            if let reward = LookKit.item(summary.nextID) {
                RewardThumb(item: Unlockable(reward), size: 56, opensPreview: false)
            } else {
                MBIconView(.trophy, size: MB.Icon.l, color: look.accent)
            }
        }
        .accessibilityIdentifier("home-season")
    }
}
