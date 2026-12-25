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

struct MBGlossCardSummary: Equatable, Sendable {
    var label: String
    var amount: Double
    var currency: Currency
    var change: Double?
    var changeShare: Double?
    var changeCaption: String
    var changeDays: Int = 0
    var cash: Double
    var digits: String
    var spoken: String

    static func == (a: MBGlossCardSummary, b: MBGlossCardSummary) -> Bool {
        a.label == b.label && a.amount == b.amount && a.cash == b.cash
            && a.currency.country.currencyCode == b.currency.country.currencyCode && a.currency.rate == b.currency.rate
            && a.change == b.change && a.changeShare == b.changeShare && a.changeCaption == b.changeCaption && a.changeDays == b.changeDays
            && a.digits == b.digits && a.spoken == b.spoken
    }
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
    var weekSales: Double
    var staffCount: Int
    var weekSpoken: String
    var weekProfitSpoken: String
    var currency: Currency
    var spark: [Double]
    var attention: Int
    var isOpen: Bool
    var mark: EmblemSpec? = nil
    var identity: CompanyIdentity
    var logoID: String = ""
    var hue: String = ""
    var styleMark: String = ""
    var backdropID: String = ""
    var today: Double? = nil
    var reason: String = ""
    var faces: [String] = []
    var payback: String = ""
}

struct GoalsTileSummary: Equatable, Sendable {
    var ready: Int
    var seasonOnly: Bool
}

enum HomeProfitRange: String, CaseIterable, Sendable, Identifiable {
    case week, month, year
    var id: String { rawValue }
    var title: String { self == .week ? "7 days" : rawValue.capitalized }
    var caption: String { self == .week ? "Last 7 days" : "This " + rawValue }
    var heading: String { self == .week ? "Profit, last 7 days" : "Profit by " + rawValue }
    func profit(_ e: GameEngine) -> Double {
        switch self {
        case .week: return e.playerLastSevenDays.estimatedProfit
        case .month: return e.state.books.profit(.month)
        case .year: return e.state.books.profit(.year)
        }
    }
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
    func span(_ points: Int) -> String {
        let back: Int = max(1, points - 1)
        return back == 1 ? "1 \(rawValue) ago" : "\(back) \(rawValue)s ago"
    }
    var emptyText: String {
        switch self {
        case .week: return "Your line starts when the first week closes"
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
    var days: [Double] = []
    var recent: [DayProfit] = []

    static func == (a: HomeProfitSummary, b: HomeProfitSummary) -> Bool {
        a.currency.country.currencyCode == b.currency.country.currencyCode && a.currency.rate == b.currency.rate && a.series == b.series && a.days == b.days && a.recent == b.recent
    }

    func of(_ range: HomeProfitRange) -> HomeProfitSeries {
        series[range] ?? HomeProfitSeries(points: [], total: 0, spoken: "")
    }
}

struct HomeWeekSummary: Equatable, Sendable {
    var headline: String
    var total: Double
    var currency: Currency
    var started: Bool
    var note: String = ""

    static func == (a: HomeWeekSummary, b: HomeWeekSummary) -> Bool {
        a.headline == b.headline && a.total == b.total && a.started == b.started && a.note == b.note
            && a.currency.country.currencyCode == b.currency.country.currencyCode && a.currency.rate == b.currency.rate
    }
}

struct HomeLocal: Equatable, Sendable {
    var holder: String
    var avatar: MBArtKey?
    var seasonExpiry: String?
    var season: HomeSeasonSummary? = nil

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
        return HomeLocal(holder: local.shown(e.state.player.name), avatar: local.hasAvatar ? .avatarHead(lookHash: local.avatar.hashValue) : nil, seasonExpiry: expiry,
                         season: HomeSeasonSummary.make(pass, today: SeasonCatalog.today()))
    }
}

struct HomeSummary: Equatable, Sendable {
    var header: HomeHeaderSummary
    var card: MBGlossCardSummary
    var goalsTile: GoalsTileSummary
    var companies: [CompanyCardSummary]
    var canStartCompany: Bool
    var profit: HomeProfitSummary
    var debt: HomeDebtSummary?
    var firstSteps: HomeFirstStepsSummary? = nil
    var groupName: String = ""
    var waitingDecisions: HomeWaitingSummary? = nil
    var today: HomeTodaySummary = HomeTodaySummary()
    var goal: HomeGoalSummary? = nil
    var season: HomeSeasonSummary? = nil
    var dayOffer: HomeDayOfferSummary? = nil
    var week: HomeWeekSummary = HomeWeekSummary(headline: "", total: 0, currency: MBSample.currency, started: false)

    static let maxCompanies = 4

    var bell: Int { (waitingDecisions?.count ?? 0) + (dayOffer == nil ? 0 : 1) }

    var isReady: Bool { !header.dateText.isEmpty }

    static let placeholder = HomeSummary(
        header: HomeHeaderSummary(name: "", level: 1, levelProgress: 0, dateText: "", avatar: nil),
        card: MBGlossCardSummary(label: "Net worth", amount: 0, currency: MBSample.currency, change: nil, changeShare: nil,
                                 changeCaption: "", cash: 0, digits: "0000", spoken: "Net worth"),
        goalsTile: GoalsTileSummary(ready: 0, seasonOnly: false),
        companies: [], canStartCompany: false,
        profit: HomeProfitSummary(currency: MBSample.currency, series: [:]),
        debt: nil)

    @MainActor
    static func make(_ e: GameEngine, cards: [MBEvent], seasonReady: Int) -> HomeSummary {
        make(e, local: HomeLocal.current(e), cards: cards, seasonReady: seasonReady)
    }

    static func comesFirst(_ a: Double, _ b: Double) -> Bool { a < 0 || b < 0 ? a < b : a > b }

    static func make(_ e: GameEngine, local: HomeLocal, cards: [MBEvent], seasonReady: Int) -> HomeSummary {
        let live: [Company] = e.state.liveCompanies
        let companies: [CompanyCardSummary] = live.map { (co: Company) -> CompanyCardSummary in makeCompany(co, e, cards: cards) }
            .sorted { (a: CompanyCardSummary, b: CompanyCardSummary) -> Bool in
                if a.attention != b.attention { return a.attention > b.attention }
                if a.weekProfit != b.weekProfit { return comesFirst(a.weekProfit, b.weekProfit) }
                return a.id < b.id
            }
        return HomeSummary(
            header: makeHeader(e, local: local), card: makeCard(e), goalsTile: makeGoalsTile(e, seasonReady: seasonReady),
            companies: companies, canStartCompany: e.canStartCompany, profit: makeProfit(e), debt: HomeDebtSummary.make(e),
            firstSteps: HomeFirstStepsSummary.make(e), groupName: e.groupName, waitingDecisions: HomeWaitingSummary.make(e),
            today: HomeTodaySummary.make(e), goal: HomeGoalSummary.make(e), season: local.season, dayOffer: HomeDayOfferSummary.make(e),
            week: makeWeek(e, companies: companies))
    }

    private static func makeWeek(_ e: GameEngine, companies: [CompanyCardSummary]) -> HomeWeekSummary {
        let total: Double = e.playerLastSevenDays.estimatedProfit
        let named: [(name: String, profit: Double)] = companies.map { (c: CompanyCardSummary) -> (name: String, profit: Double) in (name: c.name, profit: c.weekProfit) }
        let currency: Currency = e.homeCurrency
        let steps: HomeFirstStepsSummary? = HomeFirstStepsSummary.make(e)
        if companies.isEmpty {
            return HomeWeekSummary(headline: "You have no business yet", total: total, currency: currency, started: false,
                                   note: "You have " + currency.amount(e.state.cash) + " in the bank to start one.")
        }
        if let goal = steps?.goal, goal.step == .setPrice || goal.step == .nextDay {
            return HomeWeekSummary(headline: "Your first business is open", total: total, currency: currency, started: false)
        }
        return HomeWeekSummary(headline: HomeDayWords.weekHeadline(total: total, companies: named), total: total, currency: currency, started: true)
    }

    private static func makeHeader(_ e: GameEngine, local: HomeLocal) -> HomeHeaderSummary {
        let info: PlayerLevel.Info = e.playerLevel
        return HomeHeaderSummary(
            name: local.holder, level: info.level, levelProgress: info.progress, dateText: HomeDateSight.words(e),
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
        let last: Double = e.netWorth.total
        let since: HistoryChange? = e.netWorthChange(days: ChangeWords.days)
        let change: Double? = since?.amount
        let span: String = since.map { (c: HistoryChange) -> String in ChangeWords.span(c.days) } ?? ""
        var spoken: String = "Net worth, " + MBMoneyFormat.parts(last, currency: currency, signed: false, short: false).spoken
        if let change, change != 0 {
            spoken += ", " + MBMoneyFormat.parts(change, currency: currency, signed: true, short: false).spoken + " " + span
        }
        let cash: Double = e.state.accountBalance
        spoken += ", cash " + MBMoneyFormat.parts(cash, currency: currency, signed: false, short: false).spoken
        return MBGlossCardSummary(label: "Net worth", amount: last, currency: currency, change: change, changeShare: since?.share,
                                  changeCaption: span, changeDays: since?.days ?? 0, cash: cash, digits: cardDigits(e), spoken: spoken)
    }

    @MainActor
    static func makeNetWorth(_ e: GameEngine, liveCount: Int) -> NetWorthSummary {
        makeNetWorth(e, liveCount: liveCount, local: HomeLocal.current(e))
    }

    static func makeNetWorth(_ e: GameEngine, liveCount: Int, local: HomeLocal) -> NetWorthSummary {
        let currency: Currency = e.homeCurrency
        let last: Double = e.netWorth.total
        let since: HistoryChange? = e.netWorthChange(days: ChangeWords.days)
        var spokenCard: String = "Net worth, " + MBMoneyFormat.parts(last, currency: currency, signed: false, short: false).spoken
        if let since, since.amount != 0 {
            spokenCard += ", " + MBMoneyFormat.parts(since.amount, currency: currency, signed: true, short: false).spoken + " " + ChangeWords.span(since.days)
        }
        let card = MBBankCardSummary(
            label: "Net worth", amount: last, currency: currency, changeMonth: since?.amount, changeWeek: nil,
            numberLine: "\(liveCount) \(liveCount == 1 ? "COMPANY" : "COMPANIES")  \u{2022}\u{2022}\u{2022}\u{2022}  LEVEL \(e.playerLevel.level)",
            holder: local.holder, holderCaption: "HOLDER", expCaption: "EXP", expText: local.seasonExpiry ?? String(format: "12/%02d", GameCalendar.year(week: e.state.week) % 100),
            spoken: spokenCard)
        return NetWorthSummary(card: card)
    }

    private static func makeGoalsTile(_ e: GameEngine, seasonReady: Int) -> GoalsTileSummary {
        let ready: Int = e.missionsReady.count + e.claimableGoals.count + seasonReady
        return GoalsTileSummary(ready: ready, seasonOnly: seasonReady > 0 && seasonReady == ready)
    }

    static func makeProfit(_ e: GameEngine) -> HomeProfitSummary {
        let currency: Currency = e.homeCurrency
        var out: [HomeProfitRange: HomeProfitSeries] = [:]
        for range in HomeProfitRange.allCases {
            let current: Double = range.profit(e)
            let closed: [Double] = e.reports(range.kind).suffix(range.shown - 1).map { (r: PeriodReport) -> Double in r.group.pnl.profitBeforeTax }
            let points: [Double] = closed + [current]
            let spoken: String = range.caption + ", " + MBMoneyFormat.parts(current, currency: currency, signed: true, short: false).spoken
                + (closed.last.map { (p: Double) -> String in ", last " + range.rawValue + " " + MBMoneyFormat.parts(p, currency: currency, signed: true, short: false).spoken } ?? "")
            out[range] = HomeProfitSeries(points: points, total: current, spoken: spoken)
        }
        return HomeProfitSummary(currency: currency, series: out, days: Array(e.recentDayProfits.suffix(7)), recent: Array(e.recentDayList.suffix(7)))
    }

    static func kindLine(_ co: Company, _ e: GameEngine) -> String {
        let trade: String = e.tradeName(co)
        let city: String = e.cityName(co)
        return trade.caseInsensitiveCompare(co.name) == .orderedSame ? city : trade + " \u{00B7} " + city
    }

    static func plainLine(_ co: Company, _ e: GameEngine) -> String {
        switch co.status {
        case .setup: return "Finish the setup to open"
        case .open:
            let limit: SalesLimit = e.salesLimit(co)
            return plainLine(limit.kind, name: limit.name)
        default: return "Closed for now"
        }
    }

    static func plainLine(_ kind: SalesLimit.Kind, name: String?) -> String {
        switch kind {
        case .unknown: return "No full week of trading yet"
        case .demand: return "Room for more customers"
        case .capacity: return "Full: people are turned away"
        case .stopped: return "No one was served last week"
        case .held:
            switch name {
            case "Stock": return "The shelves ran out"
            case "Members": return "Members are still joining"
            default: return "Some came but did not buy"
            }
        }
    }

    static func makeCompany(_ co: Company, _ e: GameEngine, cards: [MBEvent]) -> CompanyCardSummary {
        let currency: Currency = e.homeCurrency
        let results: BusinessResults? = e.businessResults(companyID: co.id)
        let weekProfit: Double = results?.lastSevenDays.estimatedProfit ?? 0
        let weekSales: Double = results?.lastSevenDays.sales ?? 0
        let staffCount: Int = results?.staffCount ?? 0
        let history: [Double] = e.dayHistory.perCompany[co.id] ?? []
        let logo: String = e.companyLogoID(companyID: co.id)
        let status: (String, MBStatusPill.State)
        if co.status == .setup {
            status = ("Setting up", .closed)
        } else if co.status != .open {
            status = ("Closed", .closed)
        } else {
            status = ("Open", .ok)
        }
        let alert: Bool = e.state.messages.contains { (m: Message) -> Bool in m.isAlert && m.status == "open" && m.companyID == co.id }
        let tail: [Double] = Array(history.suffix(4))
        let falling: Bool = tail.count == 4 && tail[0] > tail[1] && tail[1] > tail[2] && tail[2] > tail[3]
        let named: Bool = cards.contains { (ev: MBEvent) -> Bool in ev.companyID == co.id }
        let attention: Int = alert ? 100 : falling ? 60 : named ? 10 : 0
        let staffText: String = staffCount == 1 ? "1 staff" : "\(staffCount) staff"
        let order: String? = e.supplyOutlook(companyID: co.id).flatMap { (o: SupplyOutlook) -> String? in o.byHand ? HomeTodaySummary.orderTitle([o]) : nil }
        let reason: String = order ?? plainLine(co, e)
        let faces: [String] = Array(e.state.staff(ofBusiness: co.id).compactMap { (m: StaffMember) -> String? in e.state.people[m.id]?.faceKey }.prefix(3))
        let sales: String = MBMoneyFormat.parts(weekSales, currency: currency, signed: false, short: false).spoken
        let profit: String = MBMoneyFormat.parts(weekProfit, currency: currency, signed: true, short: false).spoken
        return CompanyCardSummary(
            id: co.id, name: co.name, kindLine: kindLine(co, e),
            picture: .cell(sheet: "premises", cell: ArtLibrary.premisesKey(kind: e.data.catalog[co.type]?.premisesKind, squareMetres: nil, variant: co.id)),
            crest: TradeArt.crest(logoID: logo, tradeID: co.type),
            status: status.1, statusText: status.0, weekProfit: weekProfit, weekSales: weekSales, staffCount: staffCount,
            weekSpoken: "last 7 days: sales \(sales), estimated profit \(profit), \(staffText)",
            weekProfitSpoken: profit + " estimated profit in the last 7 days",
            currency: currency, spark: Array(history.suffix(14)), attention: attention, isOpen: co.status == .open, mark: e.businessMark(co),
            identity: CompanyIdentity.make(e, co, ownerName: ""),
            logoID: logo, hue: e.companyStyle(companyID: co.id).theme, styleMark: e.companyStyle(companyID: co.id).badge,
            backdropID: e.companyBackdrop(companyID: co.id),
            today: e.companyDayProfits(companyID: co.id).last, reason: reason, faces: faces,
            payback: e.companyPayback(companyID: co.id)?.text ?? "")
    }
}

enum ChangeWords {
    static let days: Int = 30

    static func span(_ days: Int) -> String { days == 1 ? "since yesterday" : "in \(days) days" }

    static func line(_ money: String, amount: Double, days: Int) -> String {
        if abs(amount) < 0.5 { return "No change " + span(days) }
        return (amount > 0 ? "Up " : "Down ") + money + " " + span(days)
    }
}

struct HomeWaitingSummary: Equatable, Sendable {
    var count: Int
    var jobs: Int = 0
    var messageID: Int?

    var onlyJobs: Bool { jobs == count }
    var title: String { count == 1 ? "1 thing needs you" : "\(count) things need you" }

    static func make(_ e: GameEngine) -> HomeWaitingSummary? {
        let waiting: [Message] = e.needsYou
        let listed: Set<Int> = Set(waiting.map { (m: Message) -> Int in m.id })
        let live: Set<Int> = Set(e.state.liveCompanies.map { (co: Company) -> Int in co.id })
        let offers: [Message] = e.state.messages.filter { (m: Message) -> Bool in
            m.status == "open" && !listed.contains(m.id) && live.contains(m.companyID) && GroupEntityOwnership.isOwnerOffer(m)
        }
        let jobs: Int = e.teamOverview().vacancies.filter { (v: TeamOverview.Vacancy) -> Bool in v.needed && v.companyID != nil }.count
        let count: Int = e.pendingDecisionCount + offers.count + jobs
        guard count > 0 else { return nil }
        return HomeWaitingSummary(count: count, jobs: jobs, messageID: waiting.first?.id ?? offers.first?.id)
    }
}

struct HomeDayOfferSummary: Equatable, Sendable {
    var title: String
    var detail: String

    static func make(_ e: GameEngine) -> HomeDayOfferSummary? {
        guard let offer = e.dayOffer else { return nil }
        return HomeDayOfferSummary(title: "Needs you: " + offer.title, detail: e.dayOfferDaysLeft.map { (days: Int) -> String in DayOffer.endWords(daysLeft: days) } ?? "Waiting for your answer")
    }
}
