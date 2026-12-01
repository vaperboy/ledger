import SwiftUI
import Observation
import GameCore
import Simulation
import Businesses

typealias NetWorthCardRange = MBGlowChart.Range

@MainActor @Observable
final class HomeScrollTarget {
    static let shared = HomeScrollTarget()
    var request: String?
}

extension GameStore {
    func openProfile() { openApp(.profile) }
    func openSeason() { openApp(.season) }
}

struct HomeHeaderSummary: Equatable, Sendable {
    var name: String
    var level: Int
    var levelProgress: Double
    var dateText: String
    var avatar: MBArtKey?
}

struct NetWorthSummary: Equatable, Sendable {
    var card: MBBankCardSummary
    var total: Double
    var currencyCode: String
    var series: [NetWorthCardRange: [Double]]
    var change: [NetWorthCardRange: Double]
    var labels: [NetWorthCardRange: [String]]
    var valueLabels: [NetWorthCardRange: [String]]
    var spoken: [NetWorthCardRange: String]
}

struct WeekCardSummary: Equatable, Sendable {
    var profit: Double
    var slots: [Double?]
    var labels: [String]
    var currentIndex: Int
    var spoken: String
    var inProfit: Bool?
}

struct RewardsCardSummary: Equatable, Sendable {
    var count: Int
}

struct CompanyCardSummary: Equatable, Sendable, Identifiable {
    let id: Int
    var name: String
    var kindLine: String
    var picture: MBArtKey
    var crest: MBArtKey
    var status: MBStatusPill.State
    var statusText: String
    var weekProfit: Double
    var weekProfitSpoken: String
    var currencyCode: String
    var spark: [Double]
    var attention: Int
    var isOpen: Bool
    var reason: String
}

struct GoalCardSummary: Equatable, Sendable {
    var label: String
    var title: String
    var ready: Bool
    var count: Int
    var tab: GoalsTab?
    var focus: String?
}

struct HomeSummary: Equatable, Sendable {
    var header: HomeHeaderSummary
    var netWorth: NetWorthSummary
    var week: WeekCardSummary
    var rewards: RewardsCardSummary?
    var companies: [CompanyCardSummary]
    var decisions: [DecisionCardSummary]
    var moreDecisions: Int
    var events: [MBEvent]
    var moreEvents: Int
    var goal: GoalCardSummary?
    var firstWeek: FirstWeekGoal?
    var bar: NextDayBarSummary
    var grid: [MBGridItem]
    var canStartCompany: Bool

    static let maxDecisions = 2
    static let maxEvents = 3
    static let maxWide = 2
    static let maxCompanies = 8

    static let placeholder = HomeSummary(
        header: HomeHeaderSummary(name: "", level: 1, levelProgress: 0, dateText: "", avatar: nil),
        netWorth: NetWorthSummary(
            card: MBBankCardSummary(
                label: "Net worth", amount: 0, currency: MBSample.currency, changeMonth: nil, changeWeek: nil,
                numberLine: "", holder: "", holderCaption: "HOLDER", expCaption: "EXP", expText: "", spoken: "Net worth"),
            total: 0, currencyCode: "", series: [:], change: [:], labels: [:], valueLabels: [:], spoken: [:]),
        week: WeekCardSummary(profit: 0, slots: Array(repeating: nil, count: 7), labels: ["M", "T", "W", "T", "F", "S", "S"], currentIndex: 0, spoken: "", inProfit: nil),
        rewards: nil, companies: [], decisions: [], moreDecisions: 0, events: [], moreEvents: 0, goal: nil, firstWeek: nil,
        bar: .placeholder,
        grid: [MBGridItem(id: "networth", span: .full, kind: .hero, priority: 100)],
        canStartCompany: false)

    @MainActor
    static func make(_ e: GameEngine, cards: [MBEvent], seasonReady: Int) -> HomeSummary {
        let live: [Company] = e.state.liveCompanies
        let netWorth: NetWorthSummary = makeNetWorth(e, liveCount: live.count)
        let week: WeekCardSummary = makeWeek(e, live: live)
        let claims: [GoalClaims.Claimable] = e.claimableGoals(now: Date()).filter { (c: GoalClaims.Claimable) -> Bool in c.kind != .daily }
        let missions: [PlayMissions.Entry] = PlayMissions.Period.allCases.flatMap { (p: PlayMissions.Period) -> [PlayMissions.Entry] in e.missionEntries(p) }
        let rewardCount: Int = e.missionsReady.count + claims.count + seasonReady
        let rewards: RewardsCardSummary? = rewardCount > 0 ? RewardsCardSummary(count: rewardCount) : nil
        let companies: [CompanyCardSummary] = live.map { (co: Company) -> CompanyCardSummary in makeCompany(co, e, cards: cards) }
            .sorted { (a: CompanyCardSummary, b: CompanyCardSummary) -> Bool in
                if a.attention != b.attention { return a.attention > b.attention }
                if abs(a.weekProfit) != abs(b.weekProfit) { return abs(a.weekProfit) > abs(b.weekProfit) }
                return a.id < b.id
            }
        let allDecisions: [DecisionCardSummary] = DecisionCardSummary.homeDecisions(e)
        let decisions: [DecisionCardSummary] = Array(allDecisions.prefix(maxDecisions))
        let newest: [MBEvent] = Array(cards.reversed())
        let events: [MBEvent] = Array(newest.prefix(maxEvents))
        let goal: GoalCardSummary? = GoalsFeed.next(e, missions: missions, claims: claims).map { (n: GoalsFeed.Next) -> GoalCardSummary in
            GoalCardSummary(label: n.label, title: n.title, ready: n.ready, count: n.count, tab: n.tab, focus: n.focus)
        }
        let canStart: Bool = e.canStartCompany
        var summary = HomeSummary(
            header: makeHeader(e), netWorth: netWorth, week: week, rewards: rewards, companies: companies,
            decisions: decisions, moreDecisions: max(0, allDecisions.count - decisions.count),
            events: events, moreEvents: max(0, newest.count - events.count), goal: goal,
            firstWeek: FirstWeekGoal.make(e),
            bar: NextDayBarSummary.make(e), grid: [], canStartCompany: canStart)
        summary.grid = summary.makeGrid()
        return summary
    }

    func makeGrid() -> [MBGridItem] {
        var out: [MBGridItem] = []
        var priority: Int = 100
        func add(_ id: String, _ span: MBGridItem.Span, _ kind: MBGridItem.Kind) {
            out.append(MBGridItem(id: id, span: span, kind: kind, priority: priority))
            priority -= 1
        }
        add("networth", .full, .hero)
        add("networth.chart", .full, .fit)
        for d in decisions { add("decision.\(d.id)", .full, .fit) }
        if moreDecisions > 0 { add("decisions.more", .full, .strip) }
        for ev in events { add("event.\(ev.id)", .full, .fit) }
        if moreEvents > 0 { add("events.more", .full, .strip) }
        if rewards != nil {
            add("week", .half, .half)
            add("rewards", .half, .half)
        } else {
            add("week", .full, .half)
        }
        let collapsed: Bool = companies.count > HomeSummary.maxCompanies
        let shown: [CompanyCardSummary] = collapsed ? Array(companies.prefix(HomeSummary.maxCompanies - 1)) : companies
        var wide: Int = 0
        for c in shown {
            if c.attention >= 60 && wide < HomeSummary.maxWide {
                wide += 1
                add("company.\(c.id)", .full, .wide)
            } else {
                add("company.\(c.id)", .half, .half)
            }
        }
        if collapsed { add("companies.all", .half, .half) }
        if firstWeek != nil {
            out.append(MBGridItem(id: "firstWeek", span: .full, kind: .strip, priority: 0))
        } else if goal != nil {
            add("goal", .full, .strip)
        }
        if companies.isEmpty { add("start", .full, .fit) }
        return out
    }

    @MainActor
    private static func makeHeader(_ e: GameEngine) -> HomeHeaderSummary {
        let info: PlayerLevel.Info = e.playerLevel
        let local = ProfileLocal.shared
        let name: String = local.name.isEmpty ? e.state.player.name : local.name
        return HomeHeaderSummary(
            name: name, level: info.level, levelProgress: info.progress, dateText: "\(e.homeCountry.flag) \(e.date)",
            avatar: local.hasAvatar ? .avatarHead(lookHash: local.avatar.hashValue) : nil)
    }

    private static func dropYear(_ s: String) -> String {
        var words: [Substring] = s.split(separator: " ")
        if words.count > 1 { words.removeLast() }
        return words.joined(separator: " ")
    }

    private static func words(_ v: Double, currency: Currency) -> String {
        let magnitude: Double = abs(v) / max(currency.rate, 0.000001)
        let sign: String = v < 0 ? "minus " : ""
        if magnitude >= 1_000_000_000 { return sign + String(format: "%.2f billion", magnitude / 1_000_000_000) }
        if magnitude >= 1_000_000 { return sign + String(format: "%.2f million", magnitude / 1_000_000) }
        if magnitude >= 1_000 { return sign + String(format: "%.1f thousand", magnitude / 1_000) }
        return sign + String(Int(magnitude.rounded()))
    }

    @MainActor
    private static func makeNetWorth(_ e: GameEngine, liveCount: Int) -> NetWorthSummary {
        let currency: Currency = e.homeCurrency
        let code: String = currency.country.currencyCode
        let ranges: [(NetWorthCardRange, Int)] = [(.week, 7), (.month, 30), (.year, 365)]
        var series: [NetWorthCardRange: [Double]] = [:]
        var change: [NetWorthCardRange: Double] = [:]
        var labels: [NetWorthCardRange: [String]] = [:]
        var valueLabels: [NetWorthCardRange: [String]] = [:]
        var spoken: [NetWorthCardRange: String] = [:]
        for (r, days) in ranges {
            let s: [Double] = e.netWorthSeries(days: days)
            series[r] = s
            let first: Double = s.first ?? 0
            let last: Double = s.last ?? 0
            change[r] = last - first
            let n: Int = s.count
            var dates: [String] = []
            if n > 0 {
                for i in 0..<4 {
                    let j: Int = Int((Double(i) * Double(n - 1) / 3).rounded())
                    let ago: Int = n - 1 - j
                    if r == .year {
                        dates.append(dropYear(GameCalendar.monthString(week: e.state.week - ago / 7)))
                    } else {
                        dates.append(dropYear(GameCalendar.dateString(week: e.state.week, dayOffset: e.state.day - ago)))
                    }
                }
            }
            labels[r] = dates
            let hi: Double = s.max() ?? 0
            let lo: Double = s.min() ?? 0
            valueLabels[r] = n == 0 ? [] : (0..<4).map { (i: Int) -> String in
                let v: Double = hi - (hi - lo) * Double(i) / 3
                let p: MBMoneyParts = MBMoneyFormat.parts(v, currency: currency, signed: false, short: true)
                return p.sign + p.digits + p.suffix
            }
            if n < 2 {
                spoken[r] = "Your chart starts tomorrow"
            } else {
                let pct: Double = abs(first) > 1 ? (last - first) / abs(first) * 100 : 0
                let direction: String = last > first ? "up" : last < first ? "down" : "unchanged"
                let tail: String = last == first ? "unchanged" : String(format: "%@ %.1f percent", direction, abs(pct))
                spoken[r] = "From \(words(first, currency: currency)) on \(dates.first ?? "") to \(words(last, currency: currency)) today, \(tail)"
            }
        }
        let total: Double = (series[.month]?.last) ?? (series[.week]?.last) ?? e.netWorth.total
        let month: Double? = (series[.month]?.count ?? 0) >= 2 ? change[.month] : nil
        let weekChange: Double? = (series[.week]?.count ?? 0) >= 2 ? change[.week] : nil
        let local = ProfileLocal.shared
        let holder: String = local.name.isEmpty ? e.state.player.name : local.name
        var spokenCard: String = "Net worth, " + MBMoneyFormat.parts(total, currency: currency, signed: false, short: false).spoken
        if let month, month != 0 {
            spokenCard += ", " + MBMoneyFormat.parts(month, currency: currency, signed: true, short: false).spoken + " in 30 days"
        }
        let card = MBBankCardSummary(
            label: "Net worth", amount: total, currency: currency, changeMonth: month, changeWeek: weekChange,
            numberLine: "\(liveCount) \(liveCount == 1 ? "COMPANY" : "COMPANIES")  \u{2022}\u{2022}\u{2022}\u{2022}  LEVEL \(e.playerLevel.level)",
            holder: holder, holderCaption: "HOLDER", expCaption: "EXP", expText: expiryText(e), spoken: spokenCard)
        return NetWorthSummary(
            card: card, total: total, currencyCode: code, series: series, change: change, labels: labels,
            valueLabels: valueLabels, spoken: spoken)
    }

    private static func expiryText(_ e: GameEngine) -> String {
        let pass = SeasonModel.shared.pass
        let left: Int = pass.daysLeft(today: SeasonCatalog.today())
        let date: Date = left > 0 ? Date().addingTimeInterval(Double(left) * 86_400) : Date()
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
        let parts = calendar.dateComponents([.month, .year], from: date)
        if pass.seasonDef != nil {
            return String(format: "%02d/%02d", parts.month ?? 1, (parts.year ?? 2000) % 100)
        }
        return String(format: "12/%02d", GameCalendar.year(week: e.state.week) % 100)
    }

    private static func makeWeek(_ e: GameEngine, live: [Company]) -> WeekCardSummary {
        let currency: Currency = e.homeCurrency
        let profit: Double = live.reduce(0) { (sum: Double, co: Company) -> Double in sum + Books.profit(co.books.week) }
        let today: Int = min(6, max(0, e.state.day))
        var slots: [Double?] = Array(repeating: nil, count: 7)
        for d in 0...today {
            slots[d] = live.reduce(0) { (sum: Double, co: Company) -> Double in sum + DailyTrade.soldOn(co, week: e.state.week, day: d)["r"].double }
        }
        let names: [String] = ["M", "T", "W", "T", "F", "S", "S"]
        let labels: [String] = (0..<7).map { (i: Int) -> String in
            names[GameCalendar.date(week: e.state.week, dayOffset: i).weekday % 7]
        }
        let inProfit: Bool? = profit > 0.5 ? true : profit < -0.5 ? false : nil
        let spoken: String = "This week, " + MBMoneyFormat.parts(profit, currency: currency, signed: true, short: false).spoken
        return WeekCardSummary(profit: profit, slots: slots, labels: labels, currentIndex: today, spoken: spoken, inProfit: inProfit)
    }

    private static func makeCompany(_ co: Company, _ e: GameEngine, cards: [MBEvent]) -> CompanyCardSummary {
        let health: CompanyHealth = e.companyHealth(co)
        let currency: Currency = e.currency(for: co)
        let weekProfit: Double = Books.profit(co.books.week)
        let history: [Double] = e.dayHistory.perCompany[co.id] ?? []
        let logo: String = e.companyLogoID(companyID: co.id)
        let status: (String, MBStatusPill.State)
        if co.status == .setup {
            status = ("Setting up", .closed)
        } else if co.status != .open {
            status = ("Closed", .closed)
        } else if co.cash < 0 {
            status = ("Out of cash", .bad)
        } else if health.label == "Struggling" {
            status = (health.label, .bad)
        } else if health.label == "Tight" {
            status = (health.label, .tight)
        } else {
            status = (health.label, .ok)
        }
        let alert: Bool = e.state.inbox.contains { (m: Message) -> Bool in m.isAlert && m.status == "open" && m.companyID == co.id }
        let tail: [Double] = Array(history.suffix(4))
        let falling: Bool = tail.count == 4 && tail[0] > tail[1] && tail[1] > tail[2] && tail[2] > tail[3]
        let trouble: Bool = co.cash < 0 || falling
        let tight: Bool = health.label == "Tight" || (health.runwayWeeks ?? 99) < 8
        let named: Bool = cards.contains { (ev: MBEvent) -> Bool in ev.companyID == co.id }
        let attention: Int = alert ? 100 : trouble ? 60 : tight ? 30 : named ? 10 : 0
        var reason: String = ""
        if co.cash < 0 {
            reason = "Out of cash"
        } else if falling {
            reason = "Falling three days running"
        } else if tight, let weeks = health.runwayWeeks {
            reason = "Cash lasts \(max(0, Int(weeks))) weeks"
        }
        return CompanyCardSummary(
            id: co.id, name: co.name, kindLine: e.tradeName(co) + " \u{00B7} " + e.cityName(co),
            picture: .cell(sheet: "premises", cell: ArtLibrary.premisesKey(kind: e.data.catalog[co.type]?.premisesKind, squareMetres: nil, variant: co.id)),
            crest: .cell(sheet: "logos", cell: logo),
            status: status.1, statusText: status.0, weekProfit: weekProfit,
            weekProfitSpoken: MBMoneyFormat.parts(weekProfit, currency: currency, signed: true, short: false).spoken + " this week",
            currencyCode: currency.country.currencyCode, spark: Array(history.suffix(14)), attention: attention,
            isOpen: co.status == .open, reason: reason)
    }
}
