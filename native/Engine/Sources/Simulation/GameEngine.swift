import Foundation
import GameCore
import Countries
import Employees
import Finance
import Businesses
import Investments
import Events
import SaveSystem

public struct GameEngine: Sendable {
    public private(set) var state: GameState { didSet { stateStamp = ReadMemo.nextStamp() } }
    var stateStamp: UInt64 = ReadMemo.nextStamp()
    let readMemo = ReadMemo()
    public let data: GameData
    public let context: FinanceContext
    public let events: EventLibrary
    public let marketing: MarketingTables
    let needsMemo = NeedsMemo()

    public init(state: GameState, data: GameData, events: EventLibrary, marketing: MarketingTables) {
        var state = state
        Markets.refreshNames(&state, country: data.countries.resolve(state.homeCountryCode, orHome: state.homeCountryCode))
        MarketBook.backfillCostBases(&state)
        HeldMoney.normalise(&state)
        SupplyMigration.run(&state)
        NumberStyle.home = NumberStyle(home: data.countries.resolve(state.homeCountryCode, orHome: state.homeCountryCode))
        self.state = state
        self.data = data
        self.events = events
        self.marketing = marketing
        var lending = LendingModifiers()
        lending.marginAdjustment = { [data] _, _, s in -Ambitions.loanMarginCut(s, data) }
        self.context = FinanceContext(countries: data.countries, trades: data.catalog, lending: lending)
    }

    private static let bundledResources: Result<(GameData, EventLibrary, MarketingTables), Error> = Result {
        (try GameData.bundled(), try EventLibrary.bundled(), try MarketingTables.bundled())
    }

    public static func loadResources() throws -> (GameData, EventLibrary, MarketingTables) { try bundledResources.get() }

    public static func newGame(countryCode: String, playerName: String, cityID: String? = nil, seed: Int? = nil, story: LifeStory = .loan, ambition: String? = nil,
                               tradeID: String? = nil, companyName: String? = nil, tutorial: Bool = false, channel: SalesChannel? = nil,
                               admins: Set<String>? = nil, worldRules: WorldRules? = nil) throws -> GameEngine {
        let (data, events, marketing) = try loadResources()
        guard let country = data.countries[countryCode] ?? data.countries.countries.first else { throw CocoaError(.fileReadUnknown) }
        NumberStyle.home = NumberStyle(home: country)
        let seed = seed ?? Int(Date().timeIntervalSince1970) % 2147483647
        let fxRates = ExchangeRates()
        let currency = Currency(country: country, rates: fxRates)
        let loan = currency.tidy(country.startLoan)
        var json: [String: JSONValue] = [:]
        json["v"] = .number(Double(GameState.legacyVersion))
        json["seed"] = .number(Double(seed)); json["rs"] = .number(Double(Int32(truncatingIfNeeded: seed)))
        json["uid"] = 1000; json["week"] = 0; json["day"] = 0; json["country"] = .string(country.code)
        json["player"] = .object(["name": .string(playerName.isEmpty ? "You" : playerName),
                                  "city": .string(cityID ?? country.cities[0].id), "skill": .object([:])])
        let startCash = story == .loan ? loan : 0
        json["cash"] = .number(startCash); json["cash0"] = .number(startCash); json["flow"] = .object([:])
        json["loans"] = .array([]); json["credit"] = 62; json["overdraft"] = 0
        json["overdraftLimit"] = .number(currency.scaledPrice(25000))
        json["inv"] = .object(["crypto": .object([:]), "funds": .object([:]), "deposits": .array([])])
        json["mk"] = .object([:]); json["rivals"] = .object([:]); json["cos"] = .array([]); json["npcs"] = .object([:])
        json["pool"] = .object(["acc": .array([])]); json["inbox"] = .array([]); json["news"] = .array([]); json["rep"] = .null
        json["hist"] = .object(["nw": .array([]), "cash": .array([])]); json["log"] = .array([])
        json["econ"] = .object(["phase": "steady", "dem": 1.0, "infl": 0.03, "fuel": 1.0, "mat": 1.0, "power": 1.0, "oil": 1.0, "housing": 1.0,
                                "rate": .number(max(0.0025, country.startingPolicyRate)), "left": 12, "freight": 1.0])
        json["tax"] = .object(["ytd": 0, "paid": 0, "wage": 0, "div": 0, "ytdDiv": 0, "bank": 0])
        json["office"] = .object(["tier": "home", "city": .string(cityID ?? country.cities[0].id), "since": 0, "staff": .array([]),
                                  "rep": .object(["freq": 4, "detail": "short", "only": "managed"])])
        json["group"] = .object(["ceo": .null, "regional": .array([]), "big": .number(currency.scaledPrice(5_000_000))])
        json["deals"] = .array([]); json["fundHold"] = .array([]); json["wealthPaid"] = 0
        json["stats"] = .object(["peak": 0, "bankrupt": 0, "firstWeek": 0, "years": 0, "sold": 0, "dividends": 0, "taxPaid": 0, "wagesPaid": 0])
        json["over"] = .null; json["settings"] = .object(["adv": 1, "confirm": 1]); json["flags"] = .object([:])
        json[StateKey.dayMode] = 1
        json[StateKey.saveVersion] = .number(Double(NativeSaveFormat.currentVersion))
        var state = try JSONDecoder().decode(GameState.self, from: JSONEncoder().encode(JSONValue.object(json)))
        if story == .loan {
            var l = Loan(raw: [:])
            l.id = state.makeID(); l.kind = "start"; l.name = "Start-up loan"; l.balance = loan; l.set("rate", 0); l.margin = 0.045
            l.termMonths = country.startLoanTermMonths; l.companyID = 0; l.startWeek = 0; l.isGuaranteed = false
            l.monthlyPayment = Loans.annuity(principal: loan, yearlyRate: state.economy.policyRate + 0.045, months: Double(country.startLoanTermMonths))
            state.loans.append(l)
        }
        state.economy.set("rate0", state.economy.policyRate)
        state.rest["gameID"] = .string("g\(seed)")
        PlayerGoals.startLadder(&state)
        Markets.initialize(&state, country: country)
        _ = Providers.pool(for: country.code, state: &state, countries: data.countries)
        if story == .loan {
            state.note("Welcome to Ledger. You have a start-up loan of \(currency.display(loan)). Open your first business with + on the Company tab.", tone: "good")
        } else if story == .fresh {
            let ctx = FinanceContext(countries: data.countries, trades: data.catalog)
            guard let tradeID, LifeStories.applyFresh(&state, data: data, context: ctx, tradeID: tradeID, name: companyName ?? "") else { throw CocoaError(.fileReadUnknown) }
            if let channel, SalesChannel.canChoose(channel, tradeID: tradeID), let first = state.companies.indices.first { state.companies[first].set("chan", channel.rawValue) }
            state.note("Welcome to Ledger. \(state.companies.first?.name ?? "Your business") is open. The guide shows your first steps.", tone: "good")
            if tutorial { Tutorial.start(&state) }
        } else {
            let ctx = FinanceContext(countries: data.countries, trades: data.catalog)
            guard LifeStories.applyHeir(&state, data: data, context: ctx) else { throw CocoaError(.fileReadUnknown) }
            state.note("Welcome to Ledger. The family café is yours, open and trading, with \(currency.display(state.cash)) in your account and no loan.", tone: "good")
        }
        let bank = country.pack["authorities"]["cb"].string
        state.news("\(bank): policy rate unchanged at \(NumberStyle.home.percent(state.economy.policyRate, decimals: 2)). New year, new opportunities.")
        var engine = GameEngine(state: state, data: data, events: events, marketing: marketing)
        engine.openReportBaselines()
        engine.settleTutorial()
        engine.snapshot()
        engine.recordDay()
        engine.ensureDayCard()
        if let ambition, Ambitions.path(ambition) != nil { engine.chooseAmbition(path: ambition) }
        if let worldRules { engine.state.worldRules = worldRules }
        if let admins { engine.update { s, _, ctx in GovernmentBridge.ensureHome(&s, admins: admins, context: ctx) } }
        return engine
    }

    public var netWorth: NetWorth { Valuation.netWorth(state, trades: data.catalog) }
    public var homeCurrency: Currency { context.homeCurrency(state) }
    public var homeCountry: Country { context.homeCountry(state) }
    public var date: String { GameCalendar.dateString(week: state.week, dayOffset: state.day) }

    mutating func snapshot() {
        let nw = netWorth.total
        state.netWorthHistory.append(jsRound(nw))
        if state.netWorthHistory.count > 520 { state.netWorthHistory.remove(at: 1) }
        state.stats.peakNetWorth = max(state.stats.peakNetWorth, nw)
        MarketBook.recordHistory(&state, data: data)
    }

    public mutating func update(_ body: (inout GameState, GameData, FinanceContext) -> Void) {
        body(&state, data, context)
    }

    @discardableResult
    public mutating func answer(messageID: Int, option: Int) -> Bool {
        let d = data, c = context, mk = marketing
        let ok = EventEngine.answer(&state, messageID: messageID, option: option, data: d, context: c) { s, m, idx in
            if m.actionID == StrategicDecisions.action { StrategicDecisions.answer(&s, message: m, option: idx, data: d, context: c); return true }
            if ManagerModel.handlesAnswer(m.actionID) { ManagerModel.answerGroup(&s, message: m, option: idx, data: d, context: c, marketing: mk); return true }
            if m.actionID == PromiseReminders.action { PromiseReminders.answer(&s, message: m, option: idx, data: d); return true }
            if m.actionID == Appointments.kind { Appointments.answer(&s, message: m, option: idx); return true }
            if m.actionID == HierarchyHiring.action { HierarchyHiring.answer(&s, message: m, option: idx, data: d); return true }
            if m.actionID == "staffx" { StaffTalks.answer(&s, message: m, option: idx, data: d); return true }
            if m.actionID == FixedTerm.action { FixedTerm.answer(&s, message: m, option: idx); return true }
            if m.actionID == PersonalFinance.dueAction { return TaxSettlement.answer(&s, message: m, option: idx, data: d, context: c) }
            if ["prop", "mgrraise", "mgrpoach"].contains(m.actionID) { ManagerModel.answer(&s, message: m, option: idx, data: d); return true }
            if ManagerTargets.handlesAnswer(m.actionID) { ManagerTargets.answer(&s, message: m, option: idx, data: d); return true }
            if m.actionID == FirstYear.frozenAction { return true }
            if m.actionID == "oil24" { EnergyModel.answer(&s, message: m, option: idx); return true }
            if m.actionID == "club24" { FootballModel.answerBid(&s, message: m, option: idx); return true }
            if Franchising.handlesAnswer(m.actionID) { Franchising.answer(&s, message: m, option: idx, context: c); return true }
            if Ventures.handlesAnswer(m.actionID) { return Ventures.answer(&s, message: m, option: idx, data: d, context: c) }
            if m.actionID == UsedCarDealer.offerAction { UsedCarDealer.answerOffer(&s, message: m, option: idx); return true }
            if m.actionID == SalesDesk.action { SalesDesk.answer(&s, message: m, option: idx, data: d); return true }
            if m.actionID == SalesDesk.counterAction { SalesDesk.answerCounterOffer(&s, message: m, option: idx); return true }
            if m.actionID == "acct" { KeyAccounts.answer(&s, message: m, option: idx); return true }
            if m.actionID == VolumeContracts.action { VolumeContracts.answer(&s, message: m, option: idx); return true }
            if m.actionID == "g27poach" { RivalGroups.answerPoach(&s, message: m, option: idx, data: d); return true }
            if m.actionID == WeeklyFocus.action { WeeklyFocus.answer(&s, message: m, option: idx, data: d); return true }
            if RivalStories.handlesAnswer(m.actionID) { RivalStories.answer(&s, message: m, option: idx, data: d, context: c); return true }
            if m.actionID == DailyOrders.action { DailyOrders.answer(&s, message: m, option: idx); return true }
            if m.actionID == DayMoves.action { DayMoves.answer(&s, message: m, option: idx); return true }
            if m.actionID == "fav31" { WorldAround.answerFavour(&s, message: m, option: idx, data: d); return true }
            if m.actionID == "sue16" { Lawsuits.answer(&s, message: m, option: idx, data: d); return true }
            if m.actionID == "cy56r" { Cyber.answerRansom(&s, message: m, option: idx, data: d); return true }
            if m.actionID == "cy56l" { Cyber.answerLeak(&s, message: m, option: idx, data: d); return true }
            if Stories.handlesAnswer(m.actionID) { Stories.answer(&s, message: m, option: idx, data: d); return true }
            if m.actionID == Press.interviewAction { Press.answerInterview(&s, questionIndex: m.value("data")["q"].int, option: idx); return true }
            if m.actionID == WeatherEvents.prepareAction { WeatherEvents.answerPrepare(&s, data: d, message: m, option: idx); return true }
            if m.actionID == "pay29s" { return true }
            s.note("Unknown inbox action \"\(m.actionID)\": the answer was not applied.", tone: "bad")
            return false
        }
        if ok {
            ReportCounters.add(&state, ReportCounters.Key.answered, 1)
        }
        return ok
    }

    public var hasBlockingDecision: Bool { blockingMessage != nil }

    public var blockingMessage: Message? {
        state.inbox.first { $0.status == "open" && events[$0.str("ev")]?.blocking == true }
    }

    public var openDecisions: [Message] { state.inbox.filter { $0.status == "open" } }

    public struct DayOutcome: Sendable {
        public var newMessages: [Message]
        public var completedWeek: Bool
        public var gameOver: Bool
    }

    @discardableResult
    public mutating func nextDay() -> DayOutcome {
        let before = Set(state.inbox.map { $0.id })
        state.dayMode = true
        var completed = false
        if state.isGameOver { return DayOutcome(newMessages: [], completedWeek: false, gameOver: true) }
        if state.day < 6 {
            state.day += 1
        } else {
            closeReportPeriods()
            sweepLadder()
            openWeekReport()
            state.week += 1
            state.day = 0
            completed = true
        }
        let accrual: DayAccrualMark = DayAccrual.mark(state)
        runDaySlices()
        var gross: [Int: Double] = [:]
        if !state.isGameOver {
            gross = tradeAndPay(day: state.day)
            releaseDay(state.day)
        }
        DayLoop.settle(&state, profit: DayAccrual.close(&state, mark: accrual, dailyGross: gross, data: data))
        recordDay()
        sweepLadder()
        sweepLevel()
        syncMissions()
        checkMilestones(weekClosed: completed)
        routeFreshDecisions(state.inbox.filter { !before.contains($0.id) })
        DayMoves.assignManagers(&state, data: data)
        DayMoves.openCard(&state, data: data)
        Tutorial.advance(&state, from: .nextDay)
        settleTutorial()
        let fresh = state.inbox.filter { !before.contains($0.id) }
        return DayOutcome(newMessages: fresh, completedWeek: completed, gameOver: state.isGameOver)
    }

    mutating func sweepLadder() {
        update { s, _, ctx in PlayerGoals.ladderSweep(&s, currency: ctx.homeCurrency(s)) }
    }

    mutating func tradeAndPay(day: Int) -> [Int: Double] {
        WorldWeek.openMarkets(&state, data: data)
        Engagement.runDay(&state, data: data)
        JobAds.runDay(&state, data: data)
        Agency.runDay(&state, data: data)
        StoreOrders.runDay(&state, data: data)
        ManagerOpening.runDay(&state, data: data)
        let gross: [Int: Double] = DayLoop.play(&state, day: day, data: data, context: context)
        DailyOrders.runDay(&state, data: data)
        MarketTips.runDay(&state, data: data)
        runExchangeDay()
        ProjectWeek.runDay(&state, day: day, data: data)
        Payday.onDay(&state, data: data, context: context)
        return gross
    }

    mutating func runDaySlices() {
        if state.isGameOver { return }
        HeldMoney.normalise(&state)
        if let from = state.rest["sliceStart"], !from.isNull, state.week < from.int { return }
        let day = state.day
        let mark = beginSlice()
        runCompanyModels(day: day)
        runWorldProcesses(day: day)
        endSlice(mark)
        if !state.isGameOver, GameCalendar.isMonthEnd(week: state.week, day: day) { runMonthEnd() }
    }

    struct SliceMark {
        var meBefore: Double
        var coBefore: [Int: Double]
        var txBefore: [Int: String]
        var inboxBefore: Set<Int>
        var newsBefore: Int
    }

    mutating func beginSlice() -> SliceMark {
        var coBefore: [Int: Double] = [:]
        var txBefore: [Int: String] = [:]
        for c in state.companies { coBefore[c.id] = c.cash; txBefore[c.id] = c.transactions.first.map { "\($0["w"].int):\($0["a"].double):\($0["l"].string)" } }
        state.transient.stagedPlayerLines = []
        state.transient.simulatingWeek = true
        return SliceMark(meBefore: state.cash, coBefore: coBefore, txBefore: txBefore, inboxBefore: Set(state.inbox.map { $0.id }),
                         newsBefore: (state.rest[StateKey.news]?.array ?? []).count)
    }

    mutating func endSlice(_ mark: SliceMark) {
        let rows = state.transient.stagedPlayerLines ?? []
        state.transient.stagedPlayerLines = nil
        state.transient.simulatingWeek = false
        if state.isGameOver {
            for r in rows { Ledger.addStatementLine(&state, amount: r.amount, label: r.label, companyID: r.companyID) }
            state.rest[StateKey.pendingMoney] = .null
            return
        }
        let now = HeldMoney.today(state)
        var pend = state.rest[StateKey.pendingMoney] ?? .null
        if pend.isNull { pend = .object(["v": 2, "rows": .array([]), "co": .array([]), "msgs": .array([]), "news": .array([])]) }
        let meDelta = state.cash - mark.meBefore
        var staged = rows.map { (amount: $0.amount, label: $0.label, companyID: $0.companyID) }
        let left = meDelta - staged.reduce(0) { $0 + $1.amount }
        if abs(left) >= 1 { staged.append((left, left > 0 ? "Takings and other money in" : "Other money out", 0)) }
        var rm = HashedRandom("\(state.seed):me:\(state.week):\(state.day)")
        var rowList = pend["rows"].array
        for x in staged {
            rowList.append(.object(["a": .number(x.amount), "l": .string(x.label), "co": .number(Double(x.companyID)), "d": .number(Double(now) + (rm.next() * 7).rounded(.down))]))
        }
        if meDelta != 0 { Ledger.moveRaw(&state, .me, -meDelta) }
        var coList = pend["co"].array
        for i in state.companies.indices {
            let id = state.companies[i].id
            guard let b = mark.coBefore[id] else { continue }
            guard state.companies[i].status.isLive else { continue }
            let d = state.companies[i].cash - b
            if d != 0 {
                var one = 0.0
                for t in state.companies[i].transactions {
                    if "\(t["w"].int):\(t["a"].double):\(t["l"].string)" == mark.txBefore[id] { break }
                    if t["a"].double < 0 { one += t["a"].double }
                }
                coList.append(.array([.number(Double(id)), .number(d), .number(jsRound(one)), .number(Double(now))]))
                Ledger.moveRaw(&state, .company(id), -d)
            }
        }
        var r = HashedRandom("\(state.seed):day:\(state.week):\(state.day)")
        var msgs = pend["msgs"].array
        let fresh = state.inbox.filter { !mark.inboxBefore.contains($0.id) }
        state.inbox.removeAll { !mark.inboxBefore.contains($0.id) }
        for m in fresh {
            let lag: Double = (r.next() * 7).rounded(.down)
            let immediate: Bool = m.route == .decision || m.route == .alert
            msgs.append(.object(["m": .object(m.raw), "d": .number(Double(now) + (immediate ? 0 : lag))]))
        }
        var newsList = pend["news"].array
        let allNews = state.rest[StateKey.news]?.array ?? []
        let addedNews = Array(allNews.prefix(max(0, allNews.count - mark.newsBefore)))
        state.rest[StateKey.news] = .array(Array(allNews.dropFirst(max(0, allNews.count - mark.newsBefore))))
        for n in addedNews { newsList.append(.object(["n": n, "d": .number(Double(now) + (r.next() * 7).rounded(.down))])) }
        pend["rows"] = .array(rowList)
        pend["co"] = .array(coList)
        pend["msgs"] = .array(msgs)
        pend["news"] = .array(newsList)
        state.rest[StateKey.pendingMoney] = pend
    }

    mutating func releaseDay(_ day: Int) {
        HeldMoney.normalise(&state)
        guard var P = state.rest[StateKey.pendingMoney], !P.isNull else { return }
        let now = state.week * 7 + day
        func part(_ total: Double, _ offset: Int) -> Double { jsRound(total * Double(offset + 1) / 7) - jsRound(total * Double(offset) / 7) }
        var keepRows: [JSONValue] = []
        for row in P["rows"].array {
            if row["d"].int > now { keepRows.append(row); continue }
            Ledger.moveRaw(&state, .me, row["a"].double)
            Ledger.addStatementLine(&state, amount: row["a"].double, label: row["l"].string, companyID: row["co"].int)
        }
        var keepCo: [JSONValue] = []
        for x in P["co"].array {
            let id = x[0].int, total = x[1].double, one = x[2].double
            let offset = now - x[3].int
            if offset < 0 { keepCo.append(x); continue }
            if offset > 6 { continue }
            let oneOff = one + min(0, total - one)
            let v = part(total - oneOff, offset) + (offset == 0 ? oneOff : 0)
            if v != 0, state.companyIndex(id) != nil { Ledger.moveRaw(&state, .company(id), v) }
            if offset < 6 { keepCo.append(x) }
        }
        var dueMsgs: [JSONValue] = [], keepMsgs: [JSONValue] = []
        for x in P["msgs"].array { if x["d"].int <= now { dueMsgs.append(x) } else { keepMsgs.append(x) } }
        for x in dueMsgs.reversed() { state.inbox.insert(Message(raw: x["m"].object), at: 0) }
        var news = state.rest[StateKey.news]?.array ?? []
        var keepNews: [JSONValue] = []
        for x in P["news"].array.reversed() { if x["d"].int <= now { news.insert(x["n"], at: 0) } else { keepNews.insert(x, at: 0) } }
        state.rest[StateKey.news] = .array(news)
        P["rows"] = .array(keepRows)
        P["co"] = .array(keepCo)
        P["msgs"] = .array(keepMsgs)
        P["news"] = .array(keepNews)
        state.rest[StateKey.pendingMoney] = P
    }

    mutating func openWeekReport() {
        state.rest[StateKey.weekReport] = .object(["ev": .array([]), "w": .number(Double(state.week)), "from": .number(Double(state.week)),
                                     "nw0": .number(netWorth.total), "cash0": .number(state.cash)])
    }

    mutating func runCompanyModels(day: Int) {
        for i in state.companies.indices {
            guard state.companies[i].status.isLive, GameCalendar.slot(ofCompany: state.companies[i].id) == day else { continue }
            let booked: [String: Double] = state.companies[i].books.total
            CompanyWeek.run(&state, companyIndex: i, data: data, marketing: marketing)
            DayAccrual.noteWeek(&state, companyIndex: i, before: booked)
            if state.companies[i].status == .open, let bd = data.catalog[state.companies[i].type], CompanyWeek.isSupported(bd) {
                EventEngine.spawn(&state, companyIndex: i, library: events, data: data, context: context)
            }
            if state.companies[i].status == .open || state.companies[i].status == .closed {
                var trf = state.companies[i].value("trf").array
                trf.append(.number(jsRound(((state.companies[i].lastWeek.demand != 0 ? state.companies[i].lastWeek.demand : state.companies[i].lastWeekUnits)) * 10) / 10))
                if trf.count > 52 { trf.removeFirst() }
                state.companies[i].set("trf", .array(trf))
            }
            state.companies[i].set("slotRun", .number(Double(HeldMoney.today(state))))
        }
    }

    mutating func runWorldProcesses(day: Int) {
        switch day {
        case 0:
            WorldWeek.economy(&state, data: data)
            Markets.weekly(&state)
            Luxury.weekly(&state)
            MarketEvents.weekly(&state, data: data)
            Marketplace.weekly(&state)
            PlayerInventory.weekly(&state)
        case 1:
            WorldWeek.competitors(&state, data: data)
            FootballModel.leaguesWeek(&state, data: data)
            Rivals.weekly(&state, data: data)
            PriceMoves.weekly(&state, data: data)
            LocalFame.weekly(&state, data: data)
            MarketMap.weekly(&state, data: data)
        case 2:
            Markets.fundsWeekly(&state)
            Brokerage.weekly(&state)
            FinanceManager.weekly(&state)
            SoftwareProducts.weekly(&state, data: data)
            ProjectTenders.weekly(&state, data: data, context: context)
            MarketResearch.weekly(&state, data: data)
        case 3:
            Lawsuits.weekly(&state, data: data)
            Cyber.weekly(&state, data: data)
            StaffingPlan.weekly(&state, data: data)
            Aftermath.weekly(&state, data: data, context: context)
            EventEngine.expire(&state, data: data, context: context)
            Unlocks.weekly(&state, context: context)
            Engagement.weekly(&state, data: data)
        case 4:
            StrategicDecisions.weekly(&state, data: data, context: context)
            Ventures.weekly(&state, data: data, context: context)
            Awards.weekly(&state, data: data, context: context)
            SpecialFamilies.weeklyAfter(&state, data: data, context: context)
            Chains.weekly(&state, data: data, context: context, marketing: marketing)
            ChainBranches.weekly(&state, data: data)
        case 5:
            MiscWeekly.run(&state, data: data, context: context)
            if !GameCalendar.isMonthEnd(week: state.week) { ManagerTargets.weekly(&state, data: data) }
            GovernmentBridge.weekly(&state, data: data, context: context)
        default:
            runFailureChecks()
        }
    }

    mutating func runFailureChecks() {
        Failure.warn(&state, context: context, trades: data.catalog)
        FirstYear.freezeSweep(&state, balance: data.balance)
        let bankruptcyOn = data.balance.firstYear.bankruptcyActive(week: state.week)
        for i in state.companies.indices where bankruptcyOn {
            let c = state.companies[i]
            if state.isBranch(c) { continue }
            if (c.status == .open || c.status == .closed) && c.int("loanCall") > 0 && state.week >= c.int("loanCall") && !Valuation.canCoverDebts(state, trades: data.catalog) {
                Failure.bankrupt(&state, companyIndex: i, reason: "loan", data: data, context: context)
            }
            else if (c.status == .open || c.status == .closed) && c.cash < 0 && Payday.unpaidForMonths(c, today: Payday.dayNumber(week: state.week, day: state.day)) && !Valuation.canCoverDebts(state, trades: data.catalog) {
                Failure.bankrupt(&state, companyIndex: i, reason: "unpaid", data: data, context: context)
            }
        }
        let insolvent = FinanceModel.insolventCompanies(&state, data: data)
        for id in insolvent where bankruptcyOn {
            if let i = state.companyIndex(id), !state.isBranch(state.companies[i]) { Failure.bankrupt(&state, companyIndex: i, reason: "insolvent", data: data, context: context) }
        }
        if bankruptcyOn { Failure.chainChecks(&state, data: data, context: context, insolvent: Set(insolvent)) }
        FaceBook.sweep(&state, data: data)
        snapshot()
        let ctx = context
        Failure.checkOver(&state, data: data, context: ctx, liquidate: { s, need in Brokerage.liquidate(&s, need: need, currency: ctx.homeCurrency(s)); FinanceManager.cashIn(&s, need: need) })
    }

    mutating func runMonthEnd() {
        state.transient.simulatingWeek = true
        defer { state.transient.simulatingWeek = false }
        MiscWeekly.monthly(&state, data: data, context: context)
        MonthEnd.closeMonth(&state, data: data, context: context)
        if GameCalendar.isYearEnd(week: state.week, day: state.day) { MonthEnd.closeYear(&state, data: data, context: context) }
        ManagerTargets.weekly(&state, data: data)
    }
}
