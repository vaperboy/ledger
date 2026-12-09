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
    public var loans: [Loan]
    public var credit: Double
    public var overdraftLimit: Double
    public var companies: [Company]
    public var people: [Int: Person]
    public var inbox: [Message]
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
        let hadBooks = o["books"] != nil
        books = PlayerBooks(json: take("books"))
        loans = take("loans").array.map { Loan(raw: $0.object) }
        credit = take("credit").double
        overdraftLimit = take("overdraftLimit").double
        let pooled = take("pool") == .bool(true)
        var legacyCompanyCash = 0.0
        companies = take("cos").array.map { entry in
            var raw = entry.object
            if !pooled { legacyCompanyCash += raw["cash"]?.double ?? 0 }
            Self.moveLegacyMoneyToActivity(&raw)
            return Company(raw: raw)
        }
        var ppl: [Int: Person] = [:]
        for (k, v) in take("npcs").object { if let id = Int(k) { ppl[id] = Person(raw: v.object) } }
        people = ppl
        inbox = take("inbox").array.map { Message(raw: $0.object) }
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
        cash += legacyCompanyCash
        if !hadBooks { for company in companies { books.totals.merge(company.activity.totals) } }
        if oldSavings > 0 { cash += oldSavings; openingCash += oldSavings }
        dissolveHoldings()
        retireStartupStakes()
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
        o["loans"] = .array(loans.map { .object($0.raw) })
        o["credit"] = .number(credit)
        o["overdraftLimit"] = .number(overdraftLimit)
        o["cos"] = .array(companies.map { .object($0.raw) })
        var ppl: [String: JSONValue] = [:]
        for (k, v) in people { ppl[String(k)] = .object(v.raw) }
        o["npcs"] = .object(ppl)
        o["inbox"] = .array(inbox.map { .object($0.raw) })
        o["econ"] = .object(economy.raw)
        o["tax"] = .object(tax.raw)
        o["stats"] = .object(stats.raw)
        o["log"] = .array(statement.map { .object($0.raw) })
        o["fxd"] = .object(exchangeRates.values.mapValues { .number($0) })
        o["over"] = gameOver
        var c = encoder.singleValueContainer()
        try c.encode(o)
    }

    private static func moveLegacyMoneyToActivity(_ raw: inout [String: JSONValue]) {
        let books = raw.removeValue(forKey: "bk")
        let history = raw.removeValue(forKey: "hist")
        let retained = max(0, raw["sur"]?.double ?? 0)
        for key in ["cash", "sur", "tx", "led", "retainedCash"] { raw.removeValue(forKey: key) }
        guard raw["act"] == nil, books != nil || history != nil || retained > 0 else { return }
        var activity: [String: JSONValue] = [:]
        if let books { activity["totals"] = books }
        if let history { activity["history"] = history }
        if retained > 0 { activity["retained"] = .number(retained) }
        raw["act"] = .object(activity)
    }

    public func company(_ id: Int) -> Company? { companies.first { $0.id == id } }
    public func companyIndex(_ id: Int) -> Int? { companies.firstIndex { $0.id == id } }
    public var liveCompanies: [Company] { companies.filter { $0.status.isLive } }
    public func chainStores(of co: Company) -> [Company] {
        let id = co.value("chain")
        guard !id.isNull, (rest["chains"]?.array ?? []).contains(where: { $0["id"].int == id.int }) else { return [] }
        return companies.filter { $0.status.isLive && !$0.value("chain").isNull && $0.value("chain").int == id.int }
    }
    public func isBranch(_ co: Company) -> Bool { chainStores(of: co).count >= 2 }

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
