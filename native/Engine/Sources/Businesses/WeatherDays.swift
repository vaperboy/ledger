import Foundation
import GameCore

public struct DayWeather: Equatable, Sendable {
    public var week: Int
    public var day: Int
    public var temperature: Double
    public var kind: String

    public var deliveriesLate: Bool { kind == "snow" }
}

public extension Weather {
    static let forecastDays = 5
    static let dayPull = 0.2

    static func days(country cc: String, week: Int, seed: Int, tables: WeatherTables) -> [DayWeather] {
        let whole = draw(country: cc, week: week, seed: seed, tables: tables)
        let order = (0..<7).map { (day: $0, key: HashedRandom.first("\(seed):wxd:\(cc):\(week):\($0)")) }.sorted { ($0.key, $0.day) < ($1.key, $1.day) }.map(\.day)
        let wet = Set(order.prefix(whole.kind == "storm" ? max(1, whole.rainyDays) : whole.rainyDays))
        let stormy = order.first
        let swing = (0..<7).map { Double(HashedRandom.first("\(seed):wxt:\(cc):\(week):\($0)")) * 4 - 2 }
        let middle = swing.reduce(0, +) / 7
        return (0..<7).map { day in
            let rains = wet.contains(day)
            let kind: String
            switch whole.kind {
            case "storm": kind = day == stormy ? "storm" : rains ? "rain" : "sun"
            case "snow": kind = rains ? "snow" : "cold"
            case "heat": kind = rains ? "rain" : "heat"
            case "cold": kind = rains ? "snow" : "cold"
            default: kind = rains ? "rain" : "sun"
            }
            return DayWeather(week: week, day: day, temperature: jsRound(whole.temperature + swing[day] - middle), kind: kind)
        }
    }

    static func day(country cc: String, week: Int, day: Int, seed: Int, tables: WeatherTables) -> DayWeather {
        days(country: cc, week: week, seed: seed, tables: tables)[min(6, max(0, day))]
    }

    static func forecast(country cc: String, week: Int, day: Int, seed: Int, tables: WeatherTables) -> [DayWeather] {
        let both = days(country: cc, week: week, seed: seed, tables: tables) + days(country: cc, week: week + 1, seed: seed, tables: tables)
        let from = min(6, max(0, day))
        return Array(both[from..<from + forecastDays])
    }

    static func dayMultipliers(for co: Company, trade: Trade, week: Int, seed: Int, shares: [Double], tables: WeatherTables) -> [Double] {
        let even = Array(repeating: 1.0, count: 7)
        guard let s = tables.tradeSensitivity[co.type] ?? tables.familySensitivity[trade.family], shares.count == 7 else { return even }
        let raw = days(country: co.countryCode, week: week, seed: seed, tables: tables).map { day -> Double in
            let mood = day.kind == "sun" || day.kind == "heat" ? dayPull : -dayPull
            return max(0.1, 1 + s.pleasantWeather * mood) * (s.demandByKind[day.kind] ?? 1)
        }
        let total = shares.reduce(0, +)
        let weighted = zip(raw, shares).reduce(0) { $0 + $1.0 * $1.1 }
        guard total > 0, weighted > 0 else { return even }
        return raw.map { $0 * total / weighted }
    }
}
