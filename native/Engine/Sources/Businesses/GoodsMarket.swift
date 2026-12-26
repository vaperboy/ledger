import Foundation
import GameCore
import Countries
import Production

public struct GoodsMarketRules: Codable, Equatable, Sendable {
    public struct PriceClass: Codable, Equatable, Sendable {
        public var low: Double
        public var high: Double
        public var sensitivity: Double
        public var dailyLimit: Double
    }

    public struct Local: Codable, Equatable, Sendable {
        public var markup: Double
        public var quality: Double
        public var deliveryDays: Int
        public var never: [String]
    }

    public var classes: [String: PriceClass]
    public var kinds: [String: String]
    public var approach: Double
    public var smoothingDays: Double
    public var householdSpendingPerMillion: Double
    public var importMarkupHigh: Double
    public var expressMarkup: Double
    public var deliveryDays: Int
    public var local: Local
    public var trade: TradeRules

    public static let bundled: GoodsMarketRules = {
        guard let url = Bundle.module.url(forResource: "goods_market", withExtension: "json", subdirectory: "Resources"),
              let data = try? Data(contentsOf: url),
              let rules = try? JSONDecoder().decode(GoodsMarketRules.self, from: data) else {
            fatalError("goods_market.json missing or invalid")
        }
        return rules
    }()

    public func priceClass(of kind: GoodKind) -> PriceClass? { kinds[kind.rawValue].flatMap { classes[$0] } }

    public func target(demand: Double, supply: Double, priceClass: PriceClass) -> Double {
        guard supply > 0 else { return priceClass.high }
        guard demand > 0 else { return priceClass.low }
        return clamp(pow(demand / supply, priceClass.sensitivity), priceClass.low, priceClass.high)
    }

    public func next(price: Double, target: Double, priceClass: PriceClass) -> Double {
        let limit = price * priceClass.dailyLimit
        return clamp(price + clamp((target - price) * approach, -limit, limit), priceClass.low, priceClass.high)
    }
}

public struct GoodsMarketQuote: Codable, Equatable, Sendable {
    public var good: GoodID
    public var countryCode: String
    public var price: Double
    public var demand: Double
    public var supply: Double
    public var importShare: Double?
    public var importPrice: Double?

    public init(good: GoodID, countryCode: String, price: Double, demand: Double, supply: Double, importShare: Double? = nil, importPrice: Double? = nil) {
        self.importPrice = importPrice
        self.importShare = importShare
        self.good = good
        self.countryCode = countryCode
        self.price = price
        self.demand = demand
        self.supply = supply
    }
}

public enum GoodsMarket {
    public static let key = "gmk"
    public static var rules: GoodsMarketRules { .bundled }

    enum Field {
        static let index = "p"
        static let today = "t"
        static let demand = "d"
        static let offeredToday = "o"
        static let supply = "s"
        static let madeToday = "mt"
        static let made = "cs"
        static let inputsToday = "it"
        static let inputs = "cd"
        static let serverPrice = "qp"
        static let serverDemand = "qd"
        static let serverSupply = "qs"
        static let serverImportShare = "qi"
        static let serverImportPrice = "qm"
        static let imported = "im"
        static let sold = "so"
        static let history = "h"
        static let serverHistory = "qh"
    }

    static let quotedAtKey = "gqt"
    static let sharedPricesKey = "gsp"

    static let restingIndex = 0.001
    static let restingUnits = 0.01
    public static let weeksPerMonth = 4
    public static let historyWeeks = 13
    public static let balancedBand = 0.05
    static let salesKey = "gsl"
    static let tallyKey = "gwk"
    static let closedTallyKey = "gwl"
    static let reportedWeeksLimit = 12

    public struct WeekSales: Equatable, Sendable {
        public var autoUnits = 0.0
        public var autoRevenue = 0.0
        public var handUnits = 0.0
        public var handRevenue = 0.0
        public var cost = 0.0
    }

    public static func weekSales(_ s: GameState, _ good: GoodID, countryCode: String) -> WeekSales {
        let entry = s.rest[salesKey]?[id(good, countryCode)] ?? .null
        return WeekSales(autoUnits: entry["au"].double, autoRevenue: entry["ar"].double, handUnits: entry["mu"].double, handRevenue: entry["mr"].double, cost: entry["c"].double)
    }

    public static func recordSale(_ s: inout GameState, _ good: GoodID, _ countryCode: String, units: Double, revenue: Double, cost: Double, automatic: Bool) {
        var store = s.rest[salesKey]?.object ?? [:]
        var entry = store[id(good, countryCode)]?.object ?? [:]
        for (field, amount) in [(automatic ? "au" : "mu", units), (automatic ? "ar" : "mr", revenue), ("c", cost)] {
            entry[field] = .number((entry[field]?.double ?? 0) + amount)
        }
        store[id(good, countryCode)] = .object(entry)
        s.rest[salesKey] = .object(store)
    }

    public static func priceHistory(_ s: GameState, _ good: GoodID, countryCode: String, listPrice: Double) -> [Double] {
        let entry = entry(s, good, countryCode)
        let now = price(s, good, countryCode: countryCode, listPrice: listPrice)
        if entry[Field.serverPrice].number != nil { return entry[Field.serverHistory].array.map(\.double) + [now] }
        return entry[Field.history].array.map { $0.double * listPrice } + [now]
    }

    private static func remember(_ entry: inout [String: JSONValue], day: Int) {
        guard day % 7 == 0 else { return }
        let server = entry[Field.serverPrice]?.number
        let field = server == nil ? Field.history : Field.serverHistory
        var values = entry[field]?.array ?? []
        values = Array((values + [.number(server ?? entry[Field.index]?.double ?? 1)]).suffix(historyWeeks))
        entry[field] = values.allSatisfy { abs($0.double - (server ?? 1)) <= restingIndex } && server == nil ? nil : .array(values)
    }

    public static func good(_ id: GoodID) -> ProductionGood? { GoodsUse.catalogue?.good(id) }

    public static func priceClass(of id: GoodID) -> GoodsMarketRules.PriceClass? { good(id).flatMap { rules.priceClass(of: $0.kind) } }

    static func id(_ good: GoodID, _ countryCode: String) -> String { good.rawValue + "|" + countryCode }

    static func entry(_ s: GameState, _ good: GoodID, _ countryCode: String) -> JSONValue { s.rest[key]?[id(good, countryCode)] ?? .null }

    static func change(_ s: inout GameState, _ good: GoodID, _ countryCode: String, _ body: (inout [String: JSONValue]) -> Void) {
        guard !countryCode.isEmpty, priceClass(of: good) != nil else { return }
        var store = s.rest[key]?.object ?? [:]
        var entry = store[id(good, countryCode)]?.object ?? [:]
        body(&entry)
        store[id(good, countryCode)] = .object(entry)
        s.rest[key] = .object(store)
    }

    private static func add(_ s: inout GameState, _ good: GoodID, _ countryCode: String, _ field: String, _ units: Double) {
        guard units > 0 else { return }
        change(&s, good, countryCode) { $0[field] = .number(($0[field]?.double ?? 0) + units) }
    }

    public static func wanted(_ s: inout GameState, _ good: GoodID, _ countryCode: String, units: Double) {
        add(&s, good, countryCode, Field.today, units)
    }

    public static func bought(_ s: inout GameState, _ good: GoodID, _ countryCode: String, units: Double) {
        wanted(&s, good, countryCode, units: units)
        tally(&s, good, countryCode, GoodsWeekReport.Line.boughtField, units)
    }

    public static func unmet(_ s: inout GameState, _ good: GoodID, _ countryCode: String, units: Double) {
        wanted(&s, good, countryCode, units: units)
        tally(&s, good, countryCode, GoodsWeekReport.Line.wantedField, units)
    }

    public static func produced(_ s: inout GameState, _ good: GoodID, _ countryCode: String, units: Double) {
        tally(&s, good, countryCode, GoodsWeekReport.Line.producedField, units)
    }

    private static func tally(_ s: inout GameState, _ good: GoodID, _ countryCode: String, _ field: String, _ units: Double) {
        guard units > 0, !countryCode.isEmpty, priceClass(of: good) != nil || good.rawValue.hasPrefix(ItemMarket.luxuryPrefix) || good.rawValue.hasPrefix(ItemMarket.modelPrefix) else { return }
        var record = s.rest[tallyKey]?.object ?? [:]
        if let open = record["w"]?.int, open != s.week {
            s.rest[closedTallyKey] = merged(s.rest[closedTallyKey], .object(record))
            record = [:]
        }
        var goods = record["g"]?.object ?? [:]
        var line = goods[id(good, countryCode)]?.object ?? [:]
        line[field] = .number((line[field]?.double ?? 0) + units)
        goods[id(good, countryCode)] = .object(line)
        record["w"] = .number(Double(s.week))
        record["g"] = .object(goods)
        s.rest[tallyKey] = .object(record)
    }

    public static func weekReport(_ s: GameState, countryCode: String) -> GoodsWeekReport? {
        var record = s.rest[closedTallyKey]
        if let open = s.rest[tallyKey], open["w"].int < s.week { record = merged(record, open) }
        guard let record, !record.isNull else { return nil }
        let weeks = Double(min(reportedWeeksLimit, max(1, s.week - record["f"].int)))
        var goods: [String: GoodsWeekReport.Line] = [:]
        for (name, line) in record["g"].object {
            let parts = name.split(separator: "|").map(String.init)
            guard parts.count == 2, parts[1] == countryCode else { continue }
            goods[parts[0]] = GoodsWeekReport.Line(json: .object(line.object.mapValues { .number($0.double / weeks) }))
        }
        return GoodsWeekReport(week: record["w"].int, countryCode: countryCode, goods: goods)
    }

    public static func markReported(_ s: inout GameState, week: Int) {
        if let closed = s.rest[closedTallyKey], closed["w"].int <= week { s.rest[closedTallyKey] = nil }
        if let open = s.rest[tallyKey], open["w"].int <= week, open["w"].int < s.week { s.rest[tallyKey] = nil }
    }

    private static func merged(_ closed: JSONValue?, _ open: JSONValue) -> JSONValue {
        var older = closed?.object ?? [:]
        if let from = older["f"]?.int, open["w"].int - from >= reportedWeeksLimit { older = [:] }
        var goods = older["g"]?.object ?? [:]
        for (name, line) in open["g"].object {
            var sum = goods[name]?.object ?? [:]
            for (field, units) in line.object { sum[field] = .number((sum[field]?.double ?? 0) + units.double) }
            goods[name] = .object(sum)
        }
        return .object(["f": older["f"] ?? older["w"] ?? open["w"], "w": open["w"], "g": .object(goods)])
    }

    public static func offered(_ s: inout GameState, _ good: GoodID, _ countryCode: String, units: Double) {
        add(&s, good, countryCode, Field.offeredToday, units)
    }

    public static func made(_ s: inout GameState, _ good: GoodID, _ countryCode: String, units: Double) {
        add(&s, good, countryCode, Field.madeToday, units)
    }

    public static func usedAsInput(_ s: inout GameState, _ good: GoodID, _ countryCode: String, units: Double) {
        add(&s, good, countryCode, Field.inputsToday, units)
    }

    public static func imported(_ s: inout GameState, _ good: GoodID, _ countryCode: String, units: Double) {
        bought(&s, good, countryCode, units: units)
        tally(&s, good, countryCode, GoodsWeekReport.Line.importedField, units)
        add(&s, good, countryCode, Field.imported, units)
    }

    public static func importShare(record: JSONValue, _ good: GoodID, countryCode: String) -> Double {
        let entry = record[id(good, countryCode)]
        let imports = entry[Field.imported].double
        let bought = max(imports, entry[Field.demand].double + entry[Field.today].double)
        return bought > 0 ? imports / bought : 0
    }

    public static func isQuoted(_ s: GameState, _ good: GoodID, countryCode: String) -> Bool {
        s.rest[key]?[id(good, countryCode)][Field.serverPrice].number != nil
    }

    public static let importDistance = "regional"

    public static func kindClass(of good: GoodID) -> String { Self.good(good).flatMap { rules.kinds[$0.kind.rawValue] } ?? "" }

    public static func landedPrice(_ good: GoodID, _ price: Double) -> Double {
        guard price > 0, priceClass(of: good) != nil else { return price }
        let table = TradeRoutes.table
        return price + table.freight(volume: Self.good(good)?.volume ?? 0, price: price, distance: importDistance) + table.customs(priceClass: kindClass(of: good), price: price, distance: importDistance)
    }

    public static func importPrice(record: JSONValue, _ good: GoodID, countryCode: String, listPrice: Double) -> Double {
        let market = price(record: record, good, countryCode: countryCode, listPrice: listPrice)
        let quoted = record[id(good, countryCode)][Field.serverImportPrice].number ?? 0
        let landed = quoted > 0 ? quoted : landedPrice(good, market)
        return priceClass(of: good) == nil ? landed : max(landed, market + 0.01)
    }

    public static func importPrice(_ s: GameState, _ good: GoodID, countryCode: String, listPrice: Double) -> Double {
        importPrice(record: s.rest[key] ?? .null, good, countryCode: countryCode, listPrice: listPrice)
    }

    public static func localPrice(_ s: GameState, _ good: GoodID, countryCode: String, listPrice: Double) -> Double {
        landedPrice(good, price(s, good, countryCode: countryCode, listPrice: listPrice)) * rules.local.markup
    }

    public static let autoSellKey = "asl"

    public static func autoSellGoods(_ s: GameState) -> Set<GoodID> { Set((s.rest[autoSellKey]?.array ?? []).map { GoodID(rawValue: $0.string) }) }

    public static func setAutoSell(_ s: inout GameState, _ good: GoodID, on: Bool) {
        guard priceClass(of: good) != nil else { return }
        var goods = autoSellGoods(s)
        if on { goods.insert(good) } else { goods.remove(good) }
        s.rest[autoSellKey] = goods.isEmpty ? nil : .array(goods.map(\.rawValue).sorted().map { .string($0) })
    }

    public static let autoSellFloorKey = "asf"

    public static func autoSellFloor(_ s: GameState, _ good: GoodID) -> Double { s.rest[autoSellFloorKey]?[good.rawValue].double ?? 0 }

    public static func setAutoSellFloor(_ s: inout GameState, _ good: GoodID, price: Double) {
        guard priceClass(of: good) != nil, price.isFinite else { return }
        var floors = s.rest[autoSellFloorKey]?.object ?? [:]
        floors[good.rawValue] = price > 0 ? .number((price * 100).rounded() / 100) : nil
        s.rest[autoSellFloorKey] = floors.isEmpty ? nil : .object(floors)
    }

    public static func demandLeft(_ s: GameState, _ good: GoodID, countryCode: String, countries: CountryBook) -> Double {
        max(0, flows(s, good, countryCode: countryCode, countries: countries).demand - entry(s, good, countryCode)[Field.sold].double)
    }

    public static func sold(_ s: inout GameState, _ good: GoodID, _ countryCode: String, units: Double) {
        add(&s, good, countryCode, Field.sold, units)
    }

    public static func newSalesWeek(_ s: inout GameState) {
        s.rest[salesKey] = nil
        TradeRoutes.newWeek(&s)
        guard var store = s.rest[key]?.object else { return }
        for name in store.keys {
            var entry = store[name]?.object ?? [:]
            entry[Field.sold] = nil
            store[name] = entry.isEmpty ? nil : .object(entry)
        }
        s.rest[key] = store.isEmpty ? nil : .object(store)
    }

    public static func listPrice(_ good: GoodID, costIndex: Double, inflation: Double) -> Double {
        GoodsUse.referencePrice(good, costIndex: costIndex, inflation: inflation)
    }

    public static func price(record: JSONValue, _ good: GoodID, countryCode: String, listPrice: Double) -> Double {
        let entry = record[id(good, countryCode)]
        if let quoted = entry[Field.serverPrice].number, quoted > 0 { return quoted }
        return listPrice * (entry[Field.index].number ?? 1)
    }

    public static func price(_ s: GameState, _ good: GoodID, countryCode: String, listPrice: Double) -> Double {
        price(record: s.rest[key] ?? .null, good, countryCode: countryCode, listPrice: listPrice)
    }

    public static func index(_ s: GameState, _ good: GoodID, countryCode: String) -> Double {
        entry(s, good, countryCode)[Field.index].number ?? 1
    }

    public static func householdDemand(_ good: GoodID, countryCode: String, countries: CountryBook) -> Double {
        guard let country = countries[countryCode], let base = self.good(good)?.basePrice, base > 0 else { return 1 }
        return max(1, (rules.householdSpendingPerMillion * country.populationMillions / base).rounded(.down))
    }

    public static func flows(_ s: GameState, _ good: GoodID, countryCode: String, countries: CountryBook) -> (demand: Double, supply: Double) {
        let entry = entry(s, good, countryCode)
        if entry[Field.serverPrice].number != nil { return (entry[Field.serverDemand].double, entry[Field.serverSupply].double) }
        let households = householdDemand(good, countryCode: countryCode, countries: countries)
        let background = households + entry[Field.inputs].double
        return (background + entry[Field.demand].double, max(background, entry[Field.made].double) + entry[Field.supply].double)
    }

    public static func step(_ s: inout GameState, countries: CountryBook) {
        guard var store = s.rest[key]?.object else { return }
        let keep = 1 - 1 / rules.smoothingDays
        for name in store.keys.sorted() {
            let parts = name.split(separator: "|").map(String.init)
            guard parts.count == 2, let priceClass = priceClass(of: GoodID(rawValue: parts[0])) else { continue }
            var entry = store[name]?.object ?? [:]
            for (total, today) in [(Field.demand, Field.today), (Field.supply, Field.offeredToday), (Field.made, Field.madeToday), (Field.inputs, Field.inputsToday)] {
                let next = (entry[total]?.double ?? 0) * keep + (entry[today]?.double ?? 0)
                entry[total] = next > restingUnits ? .number(next) : nil
                entry[today] = nil
            }
            if let imported = entry[Field.imported]?.double { entry[Field.imported] = imported * keep > restingUnits ? .number(imported * keep) : nil }
            if entry[Field.serverPrice] != nil { remember(&entry, day: s.day) }
            store[name] = .object(entry)
            if entry[Field.serverPrice] != nil { continue }
            s.rest[key] = .object(store)
            let flows = flows(s, GoodID(rawValue: parts[0]), countryCode: parts[1], countries: countries)
            let now = entry[Field.index]?.double ?? 1
            let next = rules.next(price: now, target: rules.target(demand: flows.demand, supply: flows.supply, priceClass: priceClass), priceClass: priceClass)
            entry[Field.index] = abs(next - 1) > restingIndex ? .number(next) : nil
            remember(&entry, day: s.day)
            store[name] = entry.isEmpty ? nil : .object(entry)
        }
        s.rest[key] = store.isEmpty ? nil : .object(store)
    }

    public static func requiresSharedPrices(_ s: GameState) -> Bool { s.rest[sharedPricesKey] != nil }

    public static func setRequiresSharedPrices(_ s: inout GameState, _ on: Bool) {
        s.rest[sharedPricesKey] = on ? .bool(true) : nil
    }

    public static func mayOfferImport(_ s: GameState, _ good: GoodID, countryCode: String) -> Bool {
        !requiresSharedPrices(s) || priceClass(of: good) == nil || isQuoted(s, good, countryCode: countryCode)
    }

    public static func quotedAt(_ s: GameState) -> Double? { s.rest[quotedAtKey]?.number }

    public static func setQuotedAt(_ s: inout GameState, _ seconds: Double) {
        s.rest[quotedAtKey] = .number(seconds)
    }

    public static func importUnit(_ s: GameState, _ good: GoodID, countryCode: String, listPrice: Double, factor: Double) -> Double {
        let landed = importPrice(s, good, countryCode: countryCode, listPrice: listPrice) * factor
        guard priceClass(of: good) != nil else { return landed }
        return max(landed, price(s, good, countryCode: countryCode, listPrice: listPrice) + 0.01)
    }

    public static func apply(_ s: inout GameState, quotes: [GoodsMarketQuote]) {
        var store = s.rest[key]?.object ?? [:]
        for name in store.keys {
            var entry = store[name]?.object ?? [:]
            entry[Field.serverPrice] = nil
            entry[Field.serverDemand] = nil
            entry[Field.serverSupply] = nil
            entry[Field.serverImportShare] = nil
            entry[Field.serverImportPrice] = nil
            store[name] = entry.isEmpty ? nil : .object(entry)
        }
        s.rest[key] = store.isEmpty ? nil : .object(store)
        for quote in quotes where quote.price > 0 {
            change(&s, quote.good, quote.countryCode) {
                $0[Field.serverPrice] = .number(quote.price)
                $0[Field.serverDemand] = .number(quote.demand)
                $0[Field.serverSupply] = .number(quote.supply)
                $0[Field.serverImportShare] = quote.importShare.map { .number($0) }
                $0[Field.serverImportPrice] = quote.importPrice.map { .number($0) }
            }
        }
    }
}

public struct GoodsWeekReport: Equatable, Sendable {
    public struct Line: Equatable, Sendable {
        static let boughtField = "b"
        static let wantedField = "w"
        static let producedField = "p"
        static let importedField = "i"
        static let ceiling = 1_000_000_000.0

        public var bought: Double
        public var wanted: Double
        public var produced: Double
        public var imported: Double

        init(json: JSONValue) {
            bought = Self.rounded(json[Self.boughtField].double)
            wanted = Self.rounded(json[Self.wantedField].double)
            produced = Self.rounded(json[Self.producedField].double)
            imported = min(bought, Self.rounded(json[Self.importedField].double))
        }

        private static func rounded(_ units: Double) -> Double { min(ceiling, max(0, (units * 10_000).rounded() / 10_000)) }
    }

    public var week: Int
    public var countryCode: String
    public var goods: [String: Line]
}

public struct GoodsMarketBoard: Decodable, Equatable, Sendable {
    public struct Row: Decodable, Equatable, Sendable {
        public var good: String
        public var price: Double?
        public var demand: Double?
        public var supply: Double?
        public var importShare: Double?
        public var importPrice: Double?
    }

    public var country: String
    public var goods: [Row]
    public var updatedAt: Double?

    public var quotes: [GoodsMarketQuote] {
        goods.compactMap { row in
            guard let price = row.price, price > 0 else { return nil }
            return GoodsMarketQuote(good: GoodID(rawValue: row.good), countryCode: country, price: price, demand: row.demand ?? 0, supply: row.supply ?? 0,
                                    importShare: row.importShare.map { min(1, max(0, $0)) }, importPrice: row.importPrice)
        }
    }
}

private extension JSONValue {
    var number: Double? {
        if case .number(let value) = self { return value }
        return nil
    }
}
