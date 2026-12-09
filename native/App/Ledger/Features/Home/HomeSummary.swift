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

enum HomeProfitRange: String, CaseIterable, Sendable, Identifiable {
    case week, month, year
    var id: String { rawValue }
    var title: String { rawValue.capitalized }
    var caption: String { "This " + rawValue }
    var kind: ReportKind {
        switch self {
        case .week: return .week
        case .month: return .month
        case .year: return .year
        }
    }
    var shown: Int {
        switch self {
        case .week: return 12
        case .month: return 12
        case .year: return 8
        }
    }
    var emptyText: String {
        switch self {
        case .week: return "Your line starts when this week closes"
        case .month: return "Your line starts when this month closes"
        case .year: return "Your line starts when this year closes"
        }
    }
}

struct HomeProfitSeries: Equatable, Sendable {
    var points: [Double]
    var total: Double
    var spoken: String
}

struct HomeProfitSummary: Equatable, Sendable {
    var currency: Currency
    var series: [HomeProfitRange: HomeProfitSeries]

    static func == (a: HomeProfitSummary, b: HomeProfitSummary) -> Bool {
        a.currency.country.currencyCode == b.currency.country.currencyCode && a.currency.rate == b.currency.rate && a.series == b.series
    }

    func of(_ range: HomeProfitRange) -> HomeProfitSeries {
        series[range] ?? HomeProfitSeries(points: [], total: 0, spoken: "")
    }
}

enum HomeRecentTarget: Equatable, Sendable {
    case bank
    case message(Int)
}

struct HomeRecentItem: Equatable, Sendable, Identifiable {
    var id: String
    var icon: MBIcon
    var title: String
    var subtitle: String
    var amount: Double?
    var target: HomeRecentTarget
    var order: Int
}

struct HomeLocal: Equatable, Sendable {
    var holder: String
    var avatar: MBArtKey?
    var seasonExpiry: String?

    @MainActor
    static func current(_ e: GameEngine) -> HomeLocal {
        let local = ProfileLocal.shared
        let pass = SeasonModel.shared.pass
        var expiry: String?
        if pass.seasonDef != nil {
            let left: Int = pass.daysLeft(today: SeasonCatalog.today())
            let date: Date = left > 0 ? Date().addingTimeInterval(Double(left) * 86_400) : Date()
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
            let parts = calendar.dateComponents([.month, .year], from: date)
            expiry = String(format: "%02d/%02d", parts.month ?? 1, (parts.year ?? 2000) % 100)
        }
        return HomeLocal(holder: local.shown(e.state.player.name), avatar: local.hasAvatar ? .avatarHead(lookHash: local.avatar.hashValue) : nil, seasonExpiry: expiry)
    }
}

struct HomeSummary: Equatable, Sendable {
    var header: HomeHeaderSummary
    var card: MBGlossCardSummary
    var goalsTile: GoalsTileSummary
    var companies: [CompanyCardSummary]
    var canStartCompany: Bool
    var profit: HomeProfitSummary
    var recent: [HomeRecentItem]

    static let maxCompanies = 4
    static let maxRecent = 6

    var isReady: Bool { !header.dateText.isEmpty }

    static let placeholder = HomeSummary(
        header: HomeHeaderSummary(name: "", level: 1, levelProgress: 0, dateText: "", avatar: nil),
        card: MBGlossCardSummary(label: "Net worth", amount: 0, currency: MBSample.currency, change: nil, changeShare: nil,
                                 changeCaption: "", cash: 0, digits: "0000", spoken: "Net worth"),
        goalsTile: GoalsTileSummary(ready: 0, seasonOnly: false),
        companies: [], canStartCompany: false,
        profit: HomeProfitSummary(currency: MBSample.currency, series: [:]),
        recent: [])

    @MainActor
    static func make(_ e: GameEngine, cards: [MBEvent], seasonReady: Int) -> HomeSummary {
        make(e, local: HomeLocal.current(e), cards: cards, seasonReady: seasonReady)
    }

    static func make(_ e: GameEngine, local: HomeLocal, cards: [MBEvent], seasonReady: Int) -> HomeSummary {
        let live: [Company] = e.state.liveCompanies
        let companies: [CompanyCardSummary] = live.map { (co: Company) -> CompanyCardSummary in makeCompany(co, e, cards: cards) }
            .sorted { (a: CompanyCardSummary, b: CompanyCardSummary) -> Bool in
                if a.attention != b.attention { return a.attention > b.attention }
                if abs(a.weekProfit) != abs(b.weekProfit) { return abs(a.weekProfit) > abs(b.weekProfit) }
                return a.id < b.id
            }
        return HomeSummary(
            header: makeHeader(e, local: local), card: makeCard(e), goalsTile: makeGoalsTile(e, seasonReady: seasonReady),
            companies: companies, canStartCompany: e.canStartCompany, profit: makeProfit(e, live: live), recent: makeRecent(e))
    }

    private static func makeHeader(_ e: GameEngine, local: HomeLocal) -> HomeHeaderSummary {
        let info: PlayerLevel.Info = e.playerLevel
        return HomeHeaderSummary(
            name: local.holder, level: info.level, levelProgress: info.progress, dateText: "\(e.homeCountry.flag) \(e.date)",
            avatar: local.avatar)
    }

    static func cardDigits(_ e: GameEngine) -> String {
        var h: UInt64 = 1_469_598_103_934_665_603
        for b in GameStore.saveID(e.state).utf8 {
            h ^= UInt64(b)
            h = h &* 1_099_511_628_211
        }
        return String(format: "%04d", Int(h % 10_000))
    }

    private static func makeCard(_ e: GameEngine) -> MBGlossCardSummary {
        let currency: Currency = e.homeCurrency
        let series: [Double] = e.netWorthSeries(days: 30)
        let first: Double = series.first ?? 0
        let last: Double = series.last ?? e.netWorth.total
        let change: Double? = series.count >= 2 ? last - first : nil
        let share: Double? = change.flatMap { (c: Double) -> Double? in abs(first) > 1 ? c / abs(first) : nil }
        var spoken: String = "Net worth, " + MBMoneyFormat.parts(last, currency: currency, signed: false, short: false).spoken
        if let change, change != 0 {
            spoken += ", " + MBMoneyFormat.parts(change, currency: currency, signed: true, short: false).spoken + " in 30 days"
        }
        let cash: Double = e.state.accountBalance
        spoken += ", cash " + MBMoneyFormat.parts(cash, currency: currency, signed: false, short: false).spoken
        return MBGlossCardSummary(label: "Net worth", amount: last, currency: currency, change: change, changeShare: share,
                                  changeCaption: "in 30 days", cash: cash, digits: cardDigits(e), spoken: spoken)
    }

    @MainActor
    static func makeNetWorth(_ e: GameEngine, liveCount: Int) -> NetWorthSummary {
        makeNetWorth(e, liveCount: liveCount, local: HomeLocal.current(e))
    }

    static func makeNetWorth(_ e: GameEngine, liveCount: Int, local: HomeLocal) -> NetWorthSummary {
        let currency: Currency = e.homeCurrency
        let series: [Double] = e.netWorthSeries(days: 30)
        let first: Double = series.first ?? 0
        let last: Double = series.last ?? e.netWorth.total
        let change: Double = last - first
        let hasLine: Bool = series.count >= 2
        var spokenCard: String = "Net worth, " + MBMoneyFormat.parts(last, currency: currency, signed: false, short: false).spoken
        if hasLine, change != 0 {
            spokenCard += ", " + MBMoneyFormat.parts(change, currency: currency, signed: true, short: false).spoken + " in 30 days"
        }
        let card = MBBankCardSummary(
            label: "Net worth", amount: last, currency: currency, changeMonth: hasLine ? change : nil, changeWeek: nil,
            numberLine: "\(liveCount) \(liveCount == 1 ? "COMPANY" : "COMPANIES")  \u{2022}\u{2022}\u{2022}\u{2022}  LEVEL \(e.playerLevel.level)",
            holder: local.holder, holderCaption: "HOLDER", expCaption: "EXP", expText: local.seasonExpiry ?? String(format: "12/%02d", GameCalendar.year(week: e.state.week) % 100),
            spoken: spokenCard)
        return NetWorthSummary(card: card)
    }

    private static func makeGoalsTile(_ e: GameEngine, seasonReady: Int) -> GoalsTileSummary {
        let ready: Int = e.missionsReady.count + e.claimableGoals.count + seasonReady
        return GoalsTileSummary(ready: ready, seasonOnly: seasonReady > 0 && seasonReady == ready)
    }

    private static func takings(_ co: Company, _ e: GameEngine) -> Double {
        e.data.catalog[co.type].map { (bd: Trade) -> Double in
            guard DailyTrade.tradesDaily(co, bd) else { return 0 }
            let log = co.value("dl")
            return !log["w"].isNull && log["w"].int == GameCalendar.cycle(companyID: co.id, week: e.state.week, day: e.state.day) ? log["r"].double : 0
        } ?? 0
    }

    private static func makeProfit(_ e: GameEngine, live: [Company]) -> HomeProfitSummary {
        let currency: Currency = e.homeCurrency
        var out: [HomeProfitRange: HomeProfitSeries] = [:]
        for range in HomeProfitRange.allCases {
            let current: Double = live.reduce(0) { (sum: Double, co: Company) -> Double in
                let books: [String: Double]
                switch range {
                case .week: books = co.activity.week
                case .month: books = co.activity.month
                case .year: books = co.activity.year
                }
                return sum + PeriodTotals.profit(books) + takings(co, e)
            }
            let closed: [Double] = e.reports(range.kind).suffix(range.shown - 1).map { (r: PeriodReport) -> Double in r.group.pnl.profitBeforeTax }
            let points: [Double] = closed + [current]
            let spoken: String = range.caption + ", " + MBMoneyFormat.parts(current, currency: currency, signed: true, short: false).spoken
                + (closed.last.map { (p: Double) -> String in ", last " + range.rawValue + " " + MBMoneyFormat.parts(p, currency: currency, signed: true, short: false).spoken } ?? "")
            out[range] = HomeProfitSeries(points: points, total: current, spoken: spoken)
        }
        return HomeProfitSummary(currency: currency, series: out)
    }

    private static func when(_ week: Int, now: Int, date: String) -> String {
        if week >= now { return "This week" }
        if week == now - 1 { return "Last week" }
        return date
    }

    private static func moneyCategory(_ kind: CompanyMovement.Kind, amount: Double) -> String {
        switch kind {
        case .other: return amount > 0 ? "Income" : "Spending"
        default: return kind.title
        }
    }

    private static func moneyIcon(_ kind: CompanyMovement.Kind, amount: Double) -> MBIcon {
        switch kind {
        case .payroll: return .team
        case .bills: return .home
        case .tax: return .document
        case .owner: return .person
        case .other: return amount > 0 ? .coinIn : .coinOut
        }
    }

    private static func makeRecent(_ e: GameEngine) -> [HomeRecentItem] {
        let now: Int = e.state.week
        var items: [HomeRecentItem] = []
        for (i, t) in e.bankTransactions(.personal, limit: maxRecent).enumerated() {
            let kind: CompanyMovement.Kind = CompanyMovement.Kind(rawValue: t.category) ?? .other
            items.append(HomeRecentItem(
                id: "money-" + t.id, icon: moneyIcon(kind, amount: t.amount), title: t.label,
                subtitle: moneyCategory(kind, amount: t.amount) + " \u{00B7} " + when(t.week, now: now, date: t.dateText),
                amount: t.amount, target: .bank, order: t.week * 100 + (t.day ?? 0) * 10 + 2 - min(i, 1)))
        }
        for m in e.companyMovements().prefix(maxRecent) {
            items.append(HomeRecentItem(
                id: "company-" + m.id, icon: moneyIcon(m.kind, amount: m.amount), title: m.label + " \u{00B7} " + m.companyName,
                subtitle: moneyCategory(m.kind, amount: m.amount) + " \u{00B7} " + when(m.week, now: now, date: GameCalendar.dateString(week: m.week)),
                amount: m.amount, target: .bank, order: m.week * 100 + 1))
        }
        let messages: [Message] = e.state.inbox
            .filter { (m: Message) -> Bool in m.isOwnerAddressed && !(m.status == "open" && !m.options.isEmpty) && !m.title.isEmpty }
            .sorted { (a: Message, b: Message) -> Bool in a.id > b.id }
        for m in messages.prefix(maxRecent) {
            let from: String = m.from.isEmpty ? "Message" : m.from
            items.append(HomeRecentItem(
                id: "message-\(m.id)", icon: m.tone == "bad" ? .warning : .inbox, title: e.localized(m.title, companyID: m.companyID),
                subtitle: from + " \u{00B7} " + when(m.week, now: now, date: GameCalendar.dateString(week: m.week)),
                amount: nil, target: .message(m.id), order: m.week * 100 + 5))
        }
        return Array(items.enumerated().sorted { (a: (offset: Int, element: HomeRecentItem), b: (offset: Int, element: HomeRecentItem)) -> Bool in
            a.element.order != b.element.order ? a.element.order > b.element.order : a.offset < b.offset
        }.map { $0.element }.prefix(maxRecent))
    }

    static func kindLine(_ co: Company, _ e: GameEngine) -> String {
        let trade: String = e.tradeName(co)
        let city: String = e.cityName(co)
        return trade.caseInsensitiveCompare(co.name) == .orderedSame ? city : trade + " \u{00B7} " + city
    }

    static func makeCompany(_ co: Company, _ e: GameEngine, cards: [MBEvent]) -> CompanyCardSummary {
        let health: CompanyHealth = e.companyHealth(co)
        let currency: Currency = e.currency(for: co)
        let weekProfit: Double = PeriodTotals.profit(co.activity.week) + takings(co, e)
        let history: [Double] = e.dayHistory.perCompany[co.id] ?? []
        let logo: String = e.companyLogoID(companyID: co.id)
        let status: (String, MBStatusPill.State)
        if co.status == .setup {
            status = ("Setting up", .closed)
        } else if co.status != .open {
            status = ("Closed", .closed)
        } else if e.state.cash < 0 {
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
        let trouble: Bool = e.state.cash < 0 || falling
        let tight: Bool = health.label == "Tight" || (health.cashLastsWeeks ?? 99) < 8
        let named: Bool = cards.contains { (ev: MBEvent) -> Bool in ev.companyID == co.id }
        let attention: Int = alert ? 100 : trouble ? 60 : tight ? 30 : named ? 10 : 0
        var reason: String = ""
        if e.state.cash < 0 {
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
