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
    public private(set) var state: GameState {
        didSet {
            if state.companies.contains(where: DayAccrual.gone) { DayAccrual.settleGone(&state) }
            stateStamp = ReadMemo.nextStamp()
        }
    }
    var stateStamp: UInt64 = ReadMemo.nextStamp()
    let readMemo = ReadMemo()
    public let data: GameData
    public let context: FinanceContext
    public let events: EventLibrary
    public let marketing: MarketingTables
    let needsMemo = NeedsMemo()
    var businessBook = ServerBusinessBook()

    public init(state: GameState, data: GameData, events: EventLibrary, marketing: MarketingTables) {
        var state = state
        var data = data
        if data.marketPurchasing == nil { data.marketPurchasing = MarketMachineSupplier() }
        Markets.refreshNames(&state, country: data.countries.resolve(state.homeCountryCode, orHome: state.homeCountryCode))
        MarketBook.backfillCostBases(&state)
        CashWatch.adopt(&state, data: data)
        state.shortenRunningPermits()
        state.closeHiddenQuestions()
        state.closeHiddenOffers()
        FaceBook.sweep(&state, data: data)
        NumberStyle.home = NumberStyle(home: data.countries.resolve(state.homeCountryCode, orHome: state.homeCountryCode))
        self.state = state
        self.data = data
        self.events = events
        self.marketing = marketing
        var lending = LendingModifiers()
        lending.marginAdjustment = { [data] _, s in -Ambitions.loanMarginCut(s, data) }
        self.context = FinanceContext(countries: data.countries, trades: data.catalog, lending: lending)
    }

    private static let bundledResources: Result<(GameData, EventLibrary, MarketingTables), Error> = Result {
        (try GameData.bundled().withMarketPurchasing(MarketMachineSupplier()), try EventLibrary.bundled(), try MarketingTables.bundled())
    }

    public static func loadResources() throws -> (GameData, EventLibrary, MarketingTables) { try bundledResources.get() }

    public static func newGame(countryCode: String, playerName: String, cityID: String? = nil, seed: Int? = nil, story: LifeStory = .loan, ambition: String? = nil,
                               tradeID: String? = nil, companyName: String? = nil, tutorial: Bool = false, channel: SalesChannel? = nil,
                               admins: Set<String>? = nil, worldRules: WorldRules? = nil, computerPlayers: ComputerPlayerScope = .full) throws -> GameEngine {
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
        json["overdraftLimit"] = .number(currency.scaledPrice(10000))
        json["inv"] = .object(["crypto": .object([:]), "funds": .object([:]), "deposits": .array([])])
        json["mk"] = .object([:]); json["cos"] = .array([]); json["npcs"] = .object([:])
        json[StateKey.messages] = .array([]); json["rep"] = .null
        json["hist"] = .object(["nw": .array([]), "cash": .array([])]); json["log"] = .array([])
        json["econ"] = .object(["phase": "steady", "dem": 1.0, "infl": 0.03, "fuel": 1.0, "mat": 1.0, "power": 1.0, "oil": 1.0, "housing": 1.0,
                                "rate": .number(max(0.0025, country.startingPolicyRate)), "left": 12, "freight": 1.0])
        json["tax"] = .object(["ytd": 0, "paid": 0, "wage": 0, "div": 0, "ytdDiv": 0, "bank": 0])
        json["office"] = .object(["tier": "home", "city": .string(cityID ?? country.cities[0].id), "since": 0,
                                  "rep": .object(["freq": 4, "detail": "short", "only": "managed"])])
        json["deals"] = .array([]); json["fundHold"] = .array([]); json["wealthPaid"] = 0
        json["stats"] = .object(["peak": 0, "bankrupt": 0, "firstWeek": 0, "years": 0, "sold": 0, "dividends": 0, "taxPaid": 0, "wagesPaid": 0])
        json["over"] = .null; json["settings"] = .object(["adv": 1, "confirm": 1]); json["flags"] = .object([:])
        json[StateKey.dayMode] = 1
        json[StateKey.saveVersion] = .number(Double(NativeSaveFormat.currentVersion))
        var state = try JSONDecoder().decode(GameState.self, from: JSONEncoder().encode(JSONValue.object(json)))
        if story == .loan {
            var l = Loan(raw: [:])
            l.id = state.makeID(); l.kind = "start"; l.name = "Start-up loan"; l.balance = loan; l.originalAmount = loan; l.set("rate", 0); l.margin = Banking.startLoanMargin
            l.termMonths = country.startLoanTermMonths; l.startWeek = 0
            l.monthlyPayment = Banking.payment(principal: loan, margin: Banking.startLoanMargin, months: Double(country.startLoanTermMonths), state: state)
            state.loans.append(l)
        }
        state.economy.set("rate0", state.economy.policyRate)
        state.ensureDistricts(country: country.code, city: state.player.cityID)
        state.rest["gameID"] = .string("g\(seed)")
        PlayerGoals.startLadder(&state)
        Markets.initialize(&state, country: country)
        _ = Providers.pool(for: country.code, state: &state, countries: data.countries)
        if story == .loan {
            let sized = StartLoanSizing.loan(base: loan, state: state, country: country, data: data, currency: currency)
            StartLoanSizing.raise(&state, to: sized, country: country)
            state.note("Welcome to Magnate. You have a start-up loan of \(currency.amount(sized)). Tap Start a business on Home to open your first business.", tone: "good")
        } else if story == .fresh {
            let ctx = FinanceContext(countries: data.countries, trades: data.catalog)
            if let tradeID {
                guard LifeStories.applyFresh(&state, data: data, context: ctx, tradeID: tradeID, name: companyName ?? "") else { throw CocoaError(.fileReadUnknown) }
                if let channel, SalesChannel.canChoose(channel, tradeID: tradeID), let first = state.companies.indices.first { state.companies[first].set("chan", channel.rawValue) }
                state.note("Welcome to Magnate. \(state.companies.first?.name ?? "Your business") is open. The guide shows your first steps.", tone: "good")
            } else {
                guard LifeStories.applySavings(&state, data: data, context: ctx) else { throw CocoaError(.fileReadUnknown) }
                state.note("Welcome to Magnate. You have \(currency.amount(state.cash)) in savings, and the bank lends what your first business costs beyond them. Tap Start a business on Home.", tone: "good")
            }
            if tutorial { Tutorial.start(&state) }
        } else {
            let ctx = FinanceContext(countries: data.countries, trades: data.catalog)
            guard LifeStories.applyHeir(&state, data: data, context: ctx) else { throw CocoaError(.fileReadUnknown) }
            state.note("Welcome to Magnate. The family café is yours, open and trading, with \(currency.amount(state.cash)) in your account and no loan.", tone: "good")
        }
        let bank = country.pack["authorities"]["cb"].string
        let newYear = GameCalendar.month(week: state.week) == 0 ? " New year, new opportunities." : ""
        state.news("\(bank): policy rate unchanged at \(Figures.percent(state.economy.policyRate, decimals: 2)).\(newYear)")
        var engine = GameEngine(state: state, data: data, events: events, marketing: marketing)
        engine.openReportBaselines()
        engine.settleTutorial()
        engine.snapshot()
        engine.recordDay()
        engine.ensureDayCard()
        if let ambition, Ambitions.path(ambition) != nil { engine.chooseAmbition(path: ambition) }
        if let worldRules { engine.state.worldRules = worldRules }
        engine.state.computerPlayerScope = computerPlayers
        engine.stockGovernmentMachineShop()
        if let admins { engine.update { s, _, ctx in GovernmentBridge.ensureHome(&s, admins: admins, context: ctx) } }
        return engine
    }

    public var netWorth: NetWorth { Valuation.netWorth(state, trades: data.catalog) }
    public var homeCurrency: Currency { context.homeCurrency(state) }
    public var homeCountry: Country { context.homeCountry(state) }
    public var date: String { GameCalendar.dateString(week: state.week, dayOffset: state.day) }

    mutating func snapshot() {
        let nw = Valuation.measureNetWorth(state, trades: data.catalog, forGoals: false).total
        state.netWorthHistory.append(jsRound(nw))
        if state.netWorthHistory.count > 520 { state.netWorthHistory.remove(at: 1) }
        state.stats.peakNetWorth = max(state.stats.peakNetWorth, nw)
        MarketBook.recordHistory(&state, data: data)
    }

    public mutating func update(_ body: (inout GameState, GameData, FinanceContext) -> Void) {
        body(&state, data, context)
    }

    public func refusal(messageID: Int, option: Int) -> String? {
        guard let m = state.messages.first(where: { $0.id == messageID }), m.status == "open" else { return nil }
        if CashWatch.code(of: m, option: option) == "borrow" { return borrowRefusal }
        if m.actionID == PersonalFinance.dueAction { return TaxSettlement.refusal(state, option: option, data: data, context: context) }
        if m.actionID == ContractPayments.lateAction, option == 0, let c = state.paymentContract(m.value("data")["id"].int), state.cash < c.owedNow { return ContractRefusal.notEnoughCash.message }
        return nil
    }

    var borrowRefusal: String? {
        let unsecured = loanAssessment(kind: "cons")
        if unsecured.approved { return nil }
        let secured = state.holdings.held(by: state.playerOwner).contains { loanAssessment(kind: "secured", security: $0.ref).approved }
        return secured ? nil : unsecured.refusal
    }

    @discardableResult
    public mutating func answer(messageID: Int, option: Int, ignored: Bool = false) -> Bool {
        if let m = state.messages.first(where: { $0.id == messageID }), CashWatch.code(of: m, option: option) == "borrow", borrowRefusal != nil { return false }
        let d = data, c = context, mk = marketing
        let answeredCompany = state.messages.first { $0.id == messageID }?.companyID
        let ok = EventEngine.answer(&state, messageID: messageID, option: option, data: d, context: c) { s, m, idx in
            if m.actionID == StrategicDecisions.action { StrategicDecisions.answer(&s, message: m, option: idx, data: d, context: c); return true }
            if ManagerModel.handlesAnswer(m.actionID) { ManagerModel.answerGroup(&s, message: m, option: idx, data: d, context: c, marketing: mk); return true }
            if m.actionID == PromiseReminders.action { PromiseReminders.answer(&s, message: m, option: idx, data: d); return true }
            if m.actionID == Appointments.kind { Appointments.answer(&s, message: m, option: idx); return true }
            if m.actionID == "staffx" { StaffTalks.answer(&s, message: m, option: idx, data: d); return true }
            if m.actionID == SupplierFailure.action { return SupplierFailure.answer(&s, message: m, option: idx, data: d) }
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
            if m.actionID == "acct" { KeyAccounts.answer(&s, message: m, option: idx); return true }
            if m.actionID == VolumeContracts.action { VolumeContracts.answer(&s, message: m, option: idx); return true }
            if m.actionID == PrivateDeals.action { PrivateDeals.answer(&s, message: m, option: idx, data: d); return true }
            if m.actionID == WeeklyFocus.action { WeeklyFocus.answer(&s, message: m, option: idx, data: d); return true }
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
            if m.actionID == ContractPayments.lateAction { return ContractPayments.answer(&s, message: m, option: idx) }
            s.note("Unknown inbox action \"\(m.actionID)\": the answer was not applied.", tone: "bad")
            return false
        }
        if ok && !ignored {
            ReportCounters.add(&state, ReportCounters.Key.answered, 1)
            if let id = answeredCompany { OwnerAttention.stamp(&state, companyID: id) }
        }
        return ok
    }



    public var openDecisions: [Message] { state.messages.filter { $0.status == "open" } }

    public struct DayOutcome: Sendable {
        public var newMessages: [Message]
        public var completedWeek: Bool
        public var gameOver: Bool
    }

    @discardableResult
    public mutating func nextDay() -> DayOutcome {
        let before = Set(state.messages.map { $0.id })
        state.dayMode = true
        var completed = false
        if state.isGameOver { return DayOutcome(newMessages: [], completedWeek: false, gameOver: true) }
        startHistoryFromToday()
        let accrual: DayAccrualMark = DayAccrual.mark(state)
        DayAccrual.lift(&state)
        if state.day < 6 {
            state.day += 1
        } else {
            DayAccrual.apply(&state)
            closeReportPeriods()
            DayAccrual.lift(&state)
            sweepLadder()
            openWeekReport()
            state.week += 1
            state.day = 0
            state.books.startWeek()
            SaveGrowth.cap(&state)
            completed = true
        }
        state.transient.dayFacts = [:]
        state.transient.dayCosts = [:]
        runWeekday()
        var gross: [Int: Double] = [:]
        if !state.isGameOver {
            gross = tradeAndPay(day: state.day)
            ContractPayments.collectDay(&state)
            Claims.runDay(&state)
            settlePolicyDates()
            TaxSettlement.day(&state, data: data, context: context)
        }
        DayLoop.settle(&state, profit: DayAccrual.close(&state, mark: accrual, dailyGross: gross, data: data, context: context))
        StorePayback.day(&state, data: data)
        recordDay()
        if !completed { sweepLadder() }
        sweepLevel()
        sweepLateGame()
        syncMissions()
        checkMilestones(weekClosed: completed)
        routeFreshDecisions(state.messages.filter { !before.contains($0.id) })
        DayMoves.assignManagers(&state, data: data)
        DayMoves.openCard(&state, data: data)
        Tutorial.advance(&state, from: .nextDay)
        Tutorial.advance(&state, from: .finish)
        settleTutorial()
        DayAccrual.apply(&state)
        let fresh = state.messages.filter { !before.contains($0.id) }
        return DayOutcome(newMessages: fresh, completedWeek: completed, gameOver: state.isGameOver)
    }

    mutating func sweepLadder() {
        update { s, _, ctx in PlayerGoals.ladderSweep(&s, currency: ctx.homeCurrency(s)) }
    }

    mutating func tradeAndPay(day: Int) -> [Int: Double] {
        WorldWeek.openMarkets(&state, data: data)
        JobAds.runDay(&state, data: data)
        Agency.runDay(&state, data: data)
        ManagerOpening.runDay(&state, data: data)
        let gross: [Int: Double] = DayLoop.play(&state, day: day, data: data, context: context)
        DailyOrders.runDay(&state, data: data)
        MarketTips.runDay(&state, data: data)
        runExchangeDay()
        ProjectWeek.runDay(&state, day: day, data: data)
        Payday.onDay(&state, data: data, context: context)
        return gross
    }

    mutating func runWeekday() {
        if state.isGameOver { return }
        if let from = state.rest[StateKey.weekWorkedOutUntil], !from.isNull, state.week < from.int { return }
        let day = state.day
        state.transient.simulatingWeek = true
        Valuation.recordDayNetWorth(&state, trades: data.catalog)
        GoodsMarket.step(&state, countries: data.countries)
        PlayerMarketWeek.arrive(&state)
        state.giveStartingLogos()
        SupplyOrders.noteRuleChange(&state)
        SupplyOrders.orderOwnGoodsByHand(&state, data: data)
        SupplyOrders.refreshOrdered(&state)
        runCompanyModels(day: day)
        runWorldProcesses(day: day)
        state.transient.simulatingWeek = false
        if !state.isGameOver, GameCalendar.isMonthEnd(week: state.week, day: day) { runMonthEnd() }
    }

    mutating func openWeekReport() {
        state.markReport(netWorth: netWorth.total)
    }

    mutating func runCompanyModels(day: Int) {
        let due = state.companies.indices.filter { state.companies[$0].status.isLive && GameCalendar.slot(ofCompany: state.companies[$0].id) == day }
        state.markCityEventDay()
        let seen = self
        state.refreshCityFootfall(companies: due, data: data, engine: seen)
        if day == 0 { state.refreshAreaLife(data: data, engine: seen) }
        for i in due { noteRegularVisits(companyID: state.companies[i].id) }
        for i in state.companies.indices {
            guard state.companies[i].status.isLive, GameCalendar.slot(ofCompany: state.companies[i].id) == day else { continue }
            DayAccrual.reverse(&state, companyIndex: i)
            let booked: [String: Double] = state.companies[i].activity.total
            let named: [GameState.DayCost] = state.transient.dayCosts[state.companies[i].id] ?? []
            UsedCarMarketBuying.run(&state, companyIndex: i, data: data)
            if SupplyOrders.byHand(state.companies[i]) { SupplyOrders.keepDeals(&state, companyIndex: i, data: data) } else { SupplierRestock.run(&state, companyIndex: i, data: data) }
            CompanyWeek.run(&state, companyIndex: i, data: data, marketing: marketing)
            state.chargeCityShopTax(companyIndex: i, before: booked, data: data)
            DayAccrual.noteWeek(&state, companyIndex: i, before: booked, named: named)
            VentureBackerPayoutWeek.settle(&state, companyIndex: i, data: data)
            state.supplierUpdateStanding(companyIndex: i, data: data)
            if state.companies[i].status == .open, let bd = data.catalog[state.companies[i].type], CompanyWeek.isSupported(bd) {
                EventEngine.spawn(&state, companyIndex: i, library: events, data: data, context: context)
            }
            if state.companies[i].status == .open || state.companies[i].status == .closed {
                var trf = state.companies[i].value("trf").array
                trf.append(.number(jsRound(((state.companies[i].lastWeek.demand != 0 ? state.companies[i].lastWeek.demand : state.companies[i].lastWeekUnits)) * 10) / 10))
                if trf.count > 52 { trf.removeFirst() }
                state.companies[i].set("trf", .array(trf))
            }
            state.companies[i].set("slotRun", .number(Double(state.week * 7 + state.day)))
        }
    }

    mutating func runWorldProcesses(day: Int) {
        switch day {
        case 0:
            WorldWeek.economy(&state, data: data)
            Markets.weekly(&state)
            Luxury.weekly(&state)
            MarketEvents.weekly(&state, data: data)
            PlayerInventory.weekly(&state)
            runHomesWeek()
            if state.computerPlayerScope != .none { PlayerMarketWeek.run(&state, data: data) }
            BusinessBids.weekly(&state, data: data)
            PlaceGuests.weekly(&state, data: data)
            BuildWeek.run(&state, data: data)
        case 1:
            WorldWeek.competitors(&state, data: data)
            FootballModel.leaguesWeek(&state, data: data)
            WorldAround.weekly(&state, data: data)
            Threat.weekly(&state, data: data)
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
            expireEvents()
            Unlocks.weekly(&state, context: context)
            Engagement.weekly(&state, data: data)
        case 4:
            StrategicDecisions.weekly(&state, data: data, context: context)
            Ventures.weekly(&state, data: data, context: context)
            VentureWorldWeek.run(&state, data: data, currency: context.homeCurrency(state), context: context)
            Awards.weekly(&state, data: data, context: context)
            SpecialFamilies.weeklyAfter(&state, data: data, context: context)
            BrandWeek.run(&state, data: data, context: context)
        case 5:
            MiscWeekly.run(&state, data: data, context: context)
            if !GameCalendar.isMonthEnd(week: state.week) { ManagerTargets.weekly(&state, data: data) }
            GovernmentBridge.weekly(&state, data: data, context: context)
        default:
            Claims.advanceShortfall(&state)
            state.bills.closeWeek(cashBelowZero: state.cash < 0)
            runFailureChecks()
        }
    }

    mutating func runFailureChecks() {
        FirstYear.noticeSweep(&state, balance: data.balance)
        FaceBook.sweep(&state, data: data)
        snapshot()
        PlayerDebt.weekly(&state, data: data, context: context)
    }

    mutating func runMonthEnd() {
        state.transient.simulatingWeek = true
        defer { state.transient.simulatingWeek = false }
        MiscWeekly.monthly(&state, data: data, context: context)
        BuildWeek.monthly(&state, data: data)
        SharedRent.monthEnd(&state)
        MonthEnd.closeMonth(&state, data: data, context: context)
        if GameCalendar.isYearEnd(week: state.week, day: state.day) {
            closeYearGoals()
            MonthEnd.closeYear(&state, data: data, context: context)
        }
        if TaxSettlement.isQuarterEnd(week: state.week, day: state.day) { TaxSettlement.issueBill(&state, context: context) }
        ManagerTargets.weekly(&state, data: data)
    }
}
