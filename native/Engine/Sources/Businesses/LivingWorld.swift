import Foundation
import GameCore

public struct WorldScene: Equatable, Sendable {
    public var closed: Bool
    public var openFrom: Int
    public var openTo: Int
    public var arrivals: [Int]
    public var staffByHour: [Int]
    public var staffTotal: Int
    public var deliveryHour: Int?
    public var weather: String
    public var temperature: Double
    public var sunrise: Double
    public var sunset: Double

    public func arrived(by hour: Int) -> Int { arrivals.prefix(max(0, min(24, hour + 1))).reduce(0, +) }
}

public enum LivingWorld {
    struct Profile {
        var from: Int
        var to: Int
        var peaks: [Double]
    }

    static func profile(_ shape: [Double]) -> Profile {
        if shape == DailyTrade.shops { return Profile(from: 8, to: 20, peaks: [12.5, 17.5]) }
        if shape == DailyTrade.leisure { return Profile(from: 11, to: 23, peaks: [13, 20]) }
        if shape == DailyTrade.care { return Profile(from: 8, to: 17, peaks: [10, 15]) }
        if shape == DailyTrade.work { return Profile(from: 9, to: 17, peaks: [10.5, 14.5]) }
        if shape == DailyTrade.sixDays { return Profile(from: 8, to: 18, peaks: [12]) }
        return Profile(from: 0, to: 24, peaks: [12, 21])
    }

    static func weights(_ p: Profile) -> [Double] {
        (0..<24).map { h in
            guard h >= p.from && h < p.to else { return 0 }
            let mid = Double(h) + 0.5
            return 0.3 + p.peaks.reduce(0) { $0 + exp(-pow(mid - $1, 2) / 4.5) }
        }
    }

    static func spread(_ total: Int, _ w: [Double]) -> [Int] {
        let sum = w.reduce(0, +)
        guard total > 0, sum > 0 else { return Array(repeating: 0, count: w.count) }
        let exact = w.map { Double(total) * $0 / sum }
        var out = exact.map { Int(saturating: $0.rounded(.down)) }
        var left = total - out.reduce(0, +)
        let rest = exact.indices.map { exact[$0] - Double(out[$0]) }
        let order = exact.indices.sorted { rest[$0] != rest[$1] ? rest[$0] > rest[$1] : $0 < $1 }
        for i in order where left > 0 && w[i] > 0 {
            out[i] += 1
            left -= 1
        }
        return out
    }

    static func daylight(_ s: GameState, _ data: GameData, country cc: String) -> (Double, Double) {
        let c = data.balance.weather.climate[cc]
        let swing = c.map { $0.temperature[6] - $0.temperature[0] } ?? 12
        let amp = min(4, abs(swing) / 5)
        let north = swing >= 0
        let m = Double(GameCalendar.month(week: s.week)) + 0.5
        let length = 12 + (north ? 1 : -1) * amp * cos(2 * Double.pi * (m - 6) / 12)
        return (12 - length / 2, 12 + length / 2)
    }

    static func crewShifts(_ s: GameState, _ co: Company, _ p: Profile, tradingDays: Double) -> [CrewShift] {
        let span = Double(p.to - p.from)
        let crew = s.staff(of: co).filter { ($0.sickUntilWeek ?? 0) <= s.week && !$0.isOffSeason }
        return crew.enumerated().map { (i, m) in
            let weekly = m.weeklyHours ?? 40 * m.partTimeShare
            let length = Int(min(span, max(3, (weekly / tradingDays).rounded())))
            let start = i % 2 == 0 ? p.from : p.to - length
            return CrewShift(id: m.id, from: start, to: start + length)
        }
    }

    static func shifts(_ s: GameState, _ co: Company, _ p: Profile, tradingDays: Double) -> (byHour: [Int], total: Int) {
        var byHour = Array(repeating: 0, count: 24)
        let crew = crewShifts(s, co, p, tradingDays: tradingDays)
        for shift in crew {
            for h in shift.from..<shift.to where h >= 0 && h < 24 { byHour[h] += 1 }
        }
        return (byHour, crew.count)
    }

    public static func scene(_ s: GameState, _ data: GameData, companyID: Int) -> WorldScene? {
        guard let co = s.company(companyID), co.status == .open, let bd = data.catalog[co.type], DailyTrade.tradesDaily(co, bd) else { return nil }
        let wd = DailyTrade.weekday(week: s.week, day: s.day)
        let shape = DailyTrade.shape(bd)
        let p = profile(shape)
        let closed = shape[wd] <= 0
        let sold = DailyTrade.soldOn(co, week: s.week, day: s.day)["u"].double
        let arrivals = closed ? Array(repeating: 0, count: 24) : spread(Int(saturating: max(0, sold).rounded()), weights(p))
        let tradingDays = Double(max(1, shape.filter { $0 > 0 }.count))
        let shifts: (byHour: [Int], total: Int) = closed ? (Array(repeating: 0, count: 24), 0) : shifts(s, co, p, tradingDays: tradingDays)
        var delivery: Int?
        if !closed, DailyTrade.kind(bd) == .goods, !co.value(CompanyKey.shelf).isNull, Shelf.isDeliveryDay(bd, weekday: wd) {
            let r = HashedRandom.first("\(s.seed):dlv:\(co.id):\(s.week):\(s.day)")
            delivery = p.from == 0 ? 5 : max(0, p.from - 1 - Int(r * 2))
        }
        let sun = daylight(s, data, country: co.countryCode)
        let w = Weather.draw(country: co.countryCode, week: s.week, seed: s.seed, tables: data.balance.weather)
        return WorldScene(closed: closed, openFrom: p.from, openTo: p.to, arrivals: arrivals, staffByHour: shifts.byHour, staffTotal: shifts.total,
                          deliveryHour: delivery, weather: w.kind, temperature: w.temperature, sunrise: sun.0, sunset: sun.1)
    }
}
