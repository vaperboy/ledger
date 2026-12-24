import Foundation
import GameCore
import Businesses
import Investments

public struct PriceBar: Equatable, Sendable {
    public var stamp: Int
    public var open: Double
    public var high: Double
    public var low: Double
    public var close: Double

    public init(stamp: Int, open: Double, high: Double, low: Double, close: Double) {
        self.stamp = stamp
        self.open = open
        self.high = high
        self.low = low
        self.close = close
    }
}

public struct PriceSeries: Equatable, Sendable {
    public var daily: [PriceBar] = []
    public var weekly: [PriceBar] = []
    public var since: Int? = nil
    public init() {}
}

public enum PriceBook {
    static let key = "pxH"
    public static let dailyKept = 29
    public static let weeklyKept = 52
    public static let portfolio = "pf"

    public static func fundKey(_ symbol: String) -> String { "f:" + symbol }
    public static func cryptoKey(_ symbol: String) -> String { "c:" + symbol }
    public static func exchangeKey(_ id: String) -> String { "x:" + id }

    public static func key(assetID: String) -> String? {
        let parts = assetID.split(separator: ":", maxSplits: 1).map { String($0) }
        guard parts.count == 2 else { return nil }
        if parts[0] == Brokerage.Kind.fund.rawValue { return fundKey(parts[1]) }
        if parts[0] == Brokerage.Kind.crypto.rawValue { return cryptoKey(parts[1]) }
        return nil
    }

    struct Entry {
        var dayStart = 0
        var closes: [Double] = []
        var weekStart = 0
        var weeks: [Double] = []

        init() {}

        init(_ v: JSONValue) {
            dayStart = v["ds"].int
            closes = v["d"].array.map { $0.double }
            weekStart = v["ws"].int
            weeks = v["w"].array.map { $0.double }
        }

        var json: JSONValue {
            .object(["ds": .number(Double(dayStart)), "d": .array(closes.map { .number($0) }),
                     "ws": .number(Double(weekStart)), "w": .array(weeks.map { .number($0) })])
        }

        var weekCount: Int { weeks.count / 4 }

        mutating func record(_ price: Double, stamp: Int) {
            let previous = closes.last
            if !closes.isEmpty && stamp == dayStart + closes.count - 1 {
                closes[closes.count - 1] = price
            } else if !closes.isEmpty && stamp == dayStart + closes.count {
                closes.append(price)
                if closes.count > PriceBook.dailyKept {
                    dayStart += closes.count - PriceBook.dailyKept
                    closes.removeFirst(closes.count - PriceBook.dailyKept)
                }
            } else {
                dayStart = stamp
                closes = [price]
            }
            recordWeek(price, week: stamp / 7, open: previous ?? price)
        }

        mutating func recordWeek(_ price: Double, week: Int, open: Double) {
            let last = weekStart + weekCount - 1
            if weekCount > 0 && week == last {
                let at = weeks.count - 4
                weeks[at + 1] = max(weeks[at + 1], price)
                weeks[at + 2] = min(weeks[at + 2], price)
                weeks[at + 3] = price
                return
            }
            var from = open
            if weekCount > 0 && week == last + 1 {
                from = weeks[weeks.count - 1]
            } else {
                weeks = []
                weekStart = week
            }
            weeks += [from, max(from, price), min(from, price), price]
            if weekCount > PriceBook.weeklyKept {
                let extra = weekCount - PriceBook.weeklyKept
                weeks.removeFirst(extra * 4)
                weekStart += extra
            }
        }

        var series: PriceSeries {
            var out = PriceSeries()
            for i in closes.indices.dropFirst() {
                let o = closes[i - 1], c = closes[i]
                out.daily.append(PriceBar(stamp: dayStart + i, open: o, high: max(o, c), low: min(o, c), close: c))
            }
            for i in 0..<weekCount {
                out.weekly.append(PriceBar(stamp: weekStart + i, open: weeks[i * 4], high: weeks[i * 4 + 1], low: weeks[i * 4 + 2], close: weeks[i * 4 + 3]))
            }
            let firstDay: Int? = closes.isEmpty ? nil : dayStart
            let firstWeek: Int? = weekCount == 0 ? nil : weekStart * 7
            out.since = [firstDay, firstWeek].compactMap { $0 }.min()
            return out
        }
    }

    static func rounded(_ v: Double) -> Double {
        guard v.isFinite, v != 0 else { return 0 }
        let step = pow(10, Double(5 - Int(floor(log10(abs(v))))))
        return (v * step).rounded() / step
    }

    public static func series(_ s: GameState, _ id: String) -> PriceSeries {
        let v = s.rest[key]?[id] ?? .null
        return v.isNull ? PriceSeries() : Entry(v).series
    }

    static func prices(_ s: GameState, data: GameData) -> [(String, Double)] {
        var out: [(String, Double)] = []
        let funds = s.rest["fundPx"] ?? .null
        for k in Markets.fundSymbols where !funds[k].isNull { out.append((fundKey(k), funds[k].double)) }
        let crypto = s.rest[StateKey.crypto] ?? .null
        for k in Markets.cryptoSymbols where !crypto[k].isNull && !crypto[k]["dead"].bool { out.append((cryptoKey(k), crypto[k]["p"].double)) }
        for (id, v) in s.rest["xch"]?["i"].object ?? [:] where !v["off"].bool { out.append((exchangeKey(id), v["c"].double)) }
        return out
    }

    static func seeded(_ s: GameState, _ id: String) -> Entry {
        var closes: [Double] = []
        var last = s.week
        if id.hasPrefix("f:") {
            closes = Markets.fundHistory(s, String(id.dropFirst(2)))
            if s.day < 2 { last -= 1 }
        } else if id.hasPrefix("c:") {
            closes = (s.rest[StateKey.crypto]?[String(id.dropFirst(2))]["h"].array ?? []).map { $0.double }
            closes = Array(closes.suffix(s.week + 1))
        } else if id == portfolio {
            var expected = s.week
            for row in (s.rest["pfH"]?.array ?? []).reversed() {
                let week = row["w"].int
                if week == s.week { continue }
                if week != expected - 1 { break }
                expected = week
                closes.insert(row["v"].double, at: 0)
            }
            last = s.week - 1
        }
        var entry = Entry()
        let used = Array(closes.suffix(weeklyKept + 1))
        guard used.count >= 2 else { return entry }
        for (i, c) in used.enumerated().dropFirst() {
            entry.recordWeek(rounded(c), week: last - (used.count - 1 - i), open: rounded(used[i - 1]))
        }
        return entry
    }

    static func record(_ s: inout GameState, data: GameData) {
        var all = s.rest[key]?.object ?? [:]
        let stamp = s.week * 7 + s.day
        var list = prices(s, data: data)
        let held = MarketBook.portfolio(s, data: data).totals.value
        if held > 0 || all[portfolio] != nil || !(s.rest["pfH"]?.array ?? []).allSatisfy({ $0["v"].double == 0 }) { list.append((portfolio, held)) }
        for (id, price) in list {
            var entry = all[id].map { Entry($0) } ?? seeded(s, id)
            entry.record(rounded(price), stamp: stamp)
            all[id] = entry.json
        }
        s.rest[key] = .object(all)
    }
}

public extension GameEngine {
    func priceSeries(_ id: String) -> PriceSeries { PriceBook.series(state, id) }
}
