import SwiftUI
import Observation
import GameCore
import Simulation
import Businesses
import Countries
import Finance

extension GameStore {
    func openProfile() { openApp(.profile) }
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
    var hasChange: Bool
    var change: Double
    var changeText: String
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
    var currency: Currency
    var spark: [Double]
    var attention: Int
    var isOpen: Bool
    var reason: String
    var world: WorldScene? = nil
}

struct GoalsTileSummary: Equatable, Sendable {
    var ready: Int
    var seasonOnly: Bool
}

struct HomeSummary: Equatable, Sendable {
    var header: HomeHeaderSummary
    var netWorth: NetWorthSummary
    var goalsTile: GoalsTileSummary
    var companies: [CompanyCardSummary]
    var goalsOpen: Bool
    var grid: [MBGridItem]
    var canStartCompany: Bool

    static let maxCompanies = 3

    static let placeholder = HomeSummary(
        header: HomeHeaderSummary(name: "", level: 1, levelProgress: 0, dateText: "", avatar: nil),
        netWorth: NetWorthSummary(
            card: MBBankCardSummary(
                label: "Net worth", amount: 0, currency: MBSample.currency, changeMonth: nil, changeWeek: nil,
                numberLine: "", holder: "", holderCaption: "HOLDER", expCaption: "EXP", expText: "", spoken: "Net worth"),
            total: 0, currencyCode: "", hasChange: false, change: 0, changeText: ""),
        goalsTile: GoalsTileSummary(ready: 0, seasonOnly: false),
        companies: [], goalsOpen: false,
        grid: [MBGridItem(id: "networth", span: .full, kind: .fit, priority: 100)],
        canStartCompany: false)

    @MainActor
    static func make(_ e: GameEngine, cards: [MBEvent], seasonReady: Int) -> HomeSummary {
        let live: [Company] = e.state.liveCompanies
        let netWorth: NetWorthSummary = makeNetWorth(e, liveCount: live.count)
        let goalsTile: GoalsTileSummary = makeGoalsTile(e, seasonReady: seasonReady)
        let companies: [CompanyCardSummary] = live.map { (co: Company) -> CompanyCardSummary in makeCompany(co, e, cards: cards) }
            .sorted { (a: CompanyCardSummary, b: CompanyCardSummary) -> Bool in
                if a.attention != b.attention { return a.attention > b.attention }
                if abs(a.weekProfit) != abs(b.weekProfit) { return abs(a.weekProfit) > abs(b.weekProfit) }
                return a.id < b.id
            }
        var summary = HomeSummary(
            header: makeHeader(e), netWorth: netWorth, goalsTile: goalsTile, companies: companies,
            goalsOpen: e.levelOpen(.goals), grid: [], canStartCompany: e.canStartCompany)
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
        add("networth", .full, .fit)
        add("companies", .full, .fit)
        return out
    }

    @MainActor
    private static func makeHeader(_ e: GameEngine) -> HomeHeaderSummary {
        let info: PlayerLevel.Info = e.playerLevel
        let local = ProfileLocal.shared
        let name: String = local.shown(e.state.player.name)
        return HomeHeaderSummary(
            name: name, level: info.level, levelProgress: info.progress, dateText: "\(e.homeCountry.flag) \(e.date)",
            avatar: local.hasAvatar ? .avatarHead(lookHash: local.avatar.hashValue) : nil)
    }

    @MainActor
    static func makeNetWorth(_ e: GameEngine, liveCount: Int) -> NetWorthSummary {
        let currency: Currency = e.homeCurrency
        let series: [Double] = e.netWorthSeries(days: 30)
        let first: Double = series.first ?? 0
        let last: Double = series.last ?? e.netWorth.total
        let change: Double = last - first
        let hasLine: Bool = series.count >= 2
        let changeText: String = MBMoneyFormat.parts(change, currency: currency, signed: true, short: false).text
        let local = ProfileLocal.shared
        let holder: String = local.shown(e.state.player.name)
        var spokenCard: String = "Net worth, " + MBMoneyFormat.parts(last, currency: currency, signed: false, short: false).spoken
        if hasLine, change != 0 {
            spokenCard += ", " + MBMoneyFormat.parts(change, currency: currency, signed: true, short: false).spoken + " in 30 days"
        }
        let card = MBBankCardSummary(
            label: "Net worth", amount: last, currency: currency, changeMonth: hasLine ? change : nil, changeWeek: nil,
            numberLine: "\(liveCount) \(liveCount == 1 ? "COMPANY" : "COMPANIES")  \u{2022}\u{2022}\u{2022}\u{2022}  LEVEL \(e.playerLevel.level)",
            holder: holder, holderCaption: "HOLDER", expCaption: "EXP", expText: expiryText(e), spoken: spokenCard)
        return NetWorthSummary(
            card: card, total: last, currencyCode: currency.country.currencyCode, hasChange: hasLine, change: change,
            changeText: changeText)
    }

    @MainActor private static func expiryText(_ e: GameEngine) -> String {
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

    @MainActor
    private static func makeGoalsTile(_ e: GameEngine, seasonReady: Int) -> GoalsTileSummary {
        let claims: [GoalClaims.Claimable] = e.claimableGoals(now: Date()).filter { (c: GoalClaims.Claimable) -> Bool in c.kind != .daily }
        let ready: Int = e.missionsReady.count + claims.count + seasonReady
        return GoalsTileSummary(
            ready: ready, seasonOnly: seasonReady > 0 && seasonReady == ready)
    }

    private static func kindLine(_ co: Company, _ e: GameEngine) -> String {
        let trade: String = e.tradeName(co)
        let city: String = e.cityName(co)
        return trade.caseInsensitiveCompare(co.name) == .orderedSame ? city : trade + " \u{00B7} " + city
    }

    static func makeCompany(_ co: Company, _ e: GameEngine, cards: [MBEvent]) -> CompanyCardSummary {
        let health: CompanyHealth = e.companyHealth(co)
        let currency: Currency = e.currency(for: co)
        let takings: Double = e.data.catalog[co.type].map { (bd: Trade) -> Double in
            guard DailyTrade.tradesDaily(co, bd) else { return 0 }
            let log = co.value("dl")
            return !log["w"].isNull && log["w"].int == GameCalendar.cycle(companyID: co.id, week: e.state.week, day: e.state.day) ? log["r"].double : 0
        } ?? 0
        let weekProfit: Double = Books.profit(co.books.week) + takings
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
        let tight: Bool = health.label == "Tight" || (health.cashLastsWeeks ?? 99) < 8
        let named: Bool = cards.contains { (ev: MBEvent) -> Bool in ev.companyID == co.id }
        let attention: Int = alert ? 100 : trouble ? 60 : tight ? 30 : named ? 10 : 0
        var reason: String = ""
        if co.cash < 0 {
            reason = "Out of cash"
        } else if falling {
            reason = "Falling three days running"
        } else if let weeks = health.cashLastsWeeks {
            reason = "Cash lasts " + CompanyFigures.runwayText(weeks: Double(weeks))
        }
        return CompanyCardSummary(
            id: co.id, name: co.name, kindLine: kindLine(co, e),
            picture: .cell(sheet: "premises", cell: ArtLibrary.premisesKey(kind: e.data.catalog[co.type]?.premisesKind, squareMetres: nil, variant: co.id)),
            crest: TradeArt.crest(logoID: logo, tradeID: co.type),
            status: status.1, statusText: status.0, weekProfit: weekProfit,
            weekProfitSpoken: MBMoneyFormat.parts(weekProfit, currency: currency, signed: true, short: false).spoken + " this week",
            currency: currency, spark: Array(history.suffix(14)), attention: attention,
            isOpen: co.status == .open, reason: reason, world: e.worldScene(companyID: co.id))
    }
}
