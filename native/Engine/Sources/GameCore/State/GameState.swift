import Foundation

public struct GameState: Codable, Equatable, Sendable {
    public static let legacyVersion = 5

    public var version: Int
    public var seed: Int
    public var random: DeterministicRandom
    public var nextID: Int
    public var week: Int
    public var day: Int
    public var homeCountryCode: String
    public var player: Player
    public package(set) var cash: Double
    public var openingCash: Double
    public var cashFlow: [String: Double]
    public var books: PlayerBooks
    public var bills: PlayerBills
    public var loans: [Loan]
    public var holdings: Holdings
    public var leases: [Lease]
    public var credit: Double
    public var overdraftLimit: Double
    public var companies: [Company]
    public var people: [Int: Person]
    public var messages: [Message]
    public var economy: Economy
    public var tax: PersonalTaxYear
    public var stats: GameStats
    public var statement: [StatementLine]
    public var exchangeRates: ExchangeDrift
    public var netWorthHistory: [Double]
    public var gameOver: JSONValue
    public var transient = Transient()
    public var rest: [String: JSONValue]

    public struct Transient: Equatable, Sendable {
        public var simulatingWeek = false
        public var accrualLifted = false
        public var dayNetWorth: DayNetWorth?
        public var ladderSweeps = 0
        public var worlds = StoredWorldCache()
        public var dayFacts: [Int: DayCompanyFacts] = [:]
        public var dayCosts: [Int: [DayCost]] = [:]
        public var cashSinceDayEnd: [DayCashMove] = []
        public var cashOfDay: [DayCashMove] = []
        public init() {}
        public static func == (lhs: Transient, rhs: Transient) -> Bool { lhs.simulatingWeek == rhs.simulatingWeek }
    }

    public struct DayCost: Equatable, Sendable {
        public var book: String
        public var name: String
        public var amount: Double
        public init(book: String, name: String, amount: Double) {
            self.book = book
            self.name = name
            self.amount = amount
        }
    }

    public struct DayCashMove: Equatable, Sendable {
        public var name: String
        public var companyID: Int?
        public var amount: Double
        public init(name: String, companyID: Int?, amount: Double) {
            self.name = name
            self.companyID = companyID
            self.amount = amount
        }
    }

    public static let dayCashMovesKept = 120

    public mutating func noteDayCost(companyID: Int, book: String, name: String, amount: Double) {
        guard amount != 0, amount.isFinite else { return }
        var list = transient.dayCosts[companyID] ?? []
        if let k = list.firstIndex(where: { $0.book == book && $0.name == name }) { list[k].amount += amount }
        else { list.append(DayCost(book: book, name: name, amount: amount)) }
        transient.dayCosts[companyID] = list
    }

    public mutating func noteCashMove(name: String, companyID: Int?, amount: Double) {
        guard amount != 0, amount.isFinite else { return }
        if let k = transient.cashSinceDayEnd.firstIndex(where: { $0.name == name && $0.companyID == companyID }) {
            transient.cashSinceDayEnd[k].amount += amount
        } else if transient.cashSinceDayEnd.count < Self.dayCashMovesKept {
            transient.cashSinceDayEnd.append(DayCashMove(name: name, companyID: companyID, amount: amount))
        }
    }

    public struct DayCompanyFacts: Sendable {
        public var week: [DayCost] = []
        public var earlierWeek: [DayCost] = []
        public var today: [DayCost] = []
        public var daily = false
        public var slotDay = false
        public var gross = 0.0
        public var fixed = 0.0
        public var interest = 0.0
        public var made = 0.0
        public var booked: [String: Double] = [:]
        public var unserved = 0.0
        public var leaving = 0.0
        public var stockLost = 0.0
        public var trace: DayTrace?
        public init() {}
    }

    public struct ExchangeDrift: Equatable, Sendable {
        public var values: [String: Double]
        public init(_ values: [String: Double] = [:]) { self.values = values }
    }

    public init(from decoder: Decoder) throws {
        var o = try decoder.singleValueContainer().decode([String: JSONValue].self)
        func take(_ k: String) -> JSONValue { o.removeValue(forKey: k) ?? .null }
        version = take("v").int
        seed = take("seed").int
        random = DeterministicRandom(state: Int32(truncatingIfNeeded: take("rs").int))
        nextID = take("uid").int
        week = take("week").int
        day = take("day").int
        homeCountryCode = take("country").string
        let oldSavings = max(0, take("sav")["bal"].double)
        var playerRaw: [String: JSONValue] = take("player").object
        playerRaw.removeValue(forKey: "age")
        player = Player(raw: playerRaw)
        cash = take("cash").double
        openingCash = take("cash0").double
        cashFlow = take("flow").object.mapValues { $0.double }
        books = PlayerBooks(json: take("books"))
        bills = PlayerBills(json: take("bills"))
        loans = take("loans").array.map { Loan(raw: $0.object) }
        holdings = Holdings(json: take(StateKey.holdings))
        leases = take(StateKey.leases).array.compactMap { Lease(json: $0) }
        credit = take("credit").double
        overdraftLimit = take("overdraftLimit").double
        companies = take("cos").array.map { Company(raw: $0.object) }
        var ppl: [Int: Person] = [:]
        for (k, v) in take("npcs").object { if let id = Int(k) { ppl[id] = Person(raw: v.object) } }
        people = ppl
        messages = take(StateKey.messages).array.map { Message(raw: $0.object) }
        economy = Economy(raw: take("econ").object)
        tax = PersonalTaxYear(raw: take("tax").object)
        stats = GameStats(raw: take("stats").object)
        statement = take("log").array.map { StatementLine(raw: $0.object) }
        exchangeRates = ExchangeDrift(take("fxd").object.mapValues { $0.double })
        netWorthHistory = take("hist")["nw"].array.map { $0.double }
        let histRest = take("hist").object.filter { $0.key != "nw" }
        gameOver = take("over")
        rest = o
        if !histRest.isEmpty { rest["hist"] = .object(histRest) }
        if oldSavings > 0 { cash += oldSavings; openingCash += oldSavings }
        dissolveHoldings()
        retireStartupStakes()
        dissolveStartupCompanies()
        dropFinanceManagers()
    }

    public func encode(to encoder: Encoder) throws {
        var o = rest
        var hist = o["hist"]?.object ?? [:]
        hist["nw"] = .array(netWorthHistory.map { .number($0) })
        if hist["cash"] == nil { hist["cash"] = .array([]) }
        o["hist"] = .object(hist)
        o["v"] = .number(Double(version))
        o["seed"] = .number(Double(seed))
        o["rs"] = .number(Double(random.state))
        o["uid"] = .number(Double(nextID))
        o["week"] = .number(Double(week))
        o["day"] = .number(Double(day))
        o["country"] = .string(homeCountryCode)
        o["player"] = .object(player.raw)
        o["cash"] = .number(cash)
        o["cash0"] = .number(openingCash)
        o["flow"] = .object(cashFlow.mapValues { .number($0) })
        o["books"] = books.json
        o["bills"] = bills.json
        o["loans"] = .array(loans.map { .object($0.raw) })
        o["credit"] = .number(credit)
        if holdings.isEmpty { o[StateKey.holdings] = nil } else { o[StateKey.holdings] = holdings.json }
        if leases.isEmpty { o[StateKey.leases] = nil } else { o[StateKey.leases] = .array(leases.map { $0.json }) }
        o["overdraftLimit"] = .number(overdraftLimit)
        o["cos"] = .array(companies.map { .object($0.raw) })
        var ppl: [String: JSONValue] = [:]
        for (k, v) in people { ppl[String(k)] = .object(v.raw) }
        o["npcs"] = .object(ppl)
        o[StateKey.messages] = .array(messages.map { .object($0.raw) })
        o["econ"] = .object(economy.raw)
        o["tax"] = .object(tax.raw)
        o["stats"] = .object(stats.raw)
        o["log"] = .array(statement.map { .object($0.raw) })
        o["fxd"] = .object(exchangeRates.values.mapValues { .number($0) })
        o["over"] = gameOver
        var c = encoder.singleValueContainer()
        try c.encode(o)
    }

    public func company(_ id: Int) -> Company? { companies.first { $0.id == id } }
    public func companyIndex(_ id: Int) -> Int? { companies.firstIndex { $0.id == id } }
    public var liveCompanies: [Company] { companies.filter { $0.status.isLive } }
    public mutating func makeID() -> Int {
        nextID += 1
        return nextID
    }

    public var isGameOver: Bool { !gameOver.isNull }

    public var dayMode: Bool {
        get { rest["dmode"]?.bool ?? false }
        set { rest["dmode"] = .number(newValue ? 1 : 0) }
    }

    public var exchangeRatesValue: [String: Double] { exchangeRates.values }
}
