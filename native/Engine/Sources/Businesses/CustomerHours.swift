import Foundation
import GameCore

public struct CustomerHours: Equatable, Sendable {
    public var openFrom: Int
    public var openTo: Int
    public var daysAgo: Int
    public var lastDay: [Int]
    public var average: [Double]
    public var daysAveraged: Int
    public var served: Int
    public var turnedAway: Int?
    public var soldOut: Int
    public var theyWait: Bool
    public var staffByHour: [Int]
    public var staffTotal: Int

    public var busiestHour: Int? {
        guard let top = lastDay.max(), top > 0 else { return nil }
        return lastDay.firstIndex(of: top)
    }
}

extension LivingWorld {
    public static let averagedDays = 7

    public static func turnedAwayLastDay(_ s: GameState, _ data: GameData, companyID: Int) -> Int {
        guard let co = s.company(companyID), co.status == .open, let bd = data.catalog[co.type], DailyTrade.tradesDaily(co, bd), DailyTrade.servesWalkIns(bd) else { return 0 }
        let shape = DailyTrade.shape(bd)
        let now = s.week * 7 + s.day
        var stamp = now
        while stamp >= 0 && now - stamp < 2 * averagedDays {
            let row = DailyTrade.soldOn(co, week: stamp / 7, day: stamp % 7)
            if !row.isNull && shape[DailyTrade.weekday(week: stamp / 7, day: stamp % 7)] > 0 { return max(0, row["x"].int) }
            stamp -= 1
        }
        return 0
    }

    public static func customerHours(_ s: GameState, _ data: GameData, companyID: Int) -> CustomerHours? {
        guard let co = s.company(companyID), co.status == .open, let bd = data.catalog[co.type], DailyTrade.tradesDaily(co, bd), DailyTrade.servesWalkIns(bd) else { return nil }
        let shape = DailyTrade.shape(bd)
        let p = profile(shape)
        let w = weights(p)
        let now = s.week * 7 + s.day
        var rows: [(stamp: Int, units: Int, away: Int?, soldOut: Int)] = []
        var stamp = now
        while stamp >= 0 && now - stamp < 2 * averagedDays && rows.count < averagedDays {
            let row = DailyTrade.soldOn(co, week: stamp / 7, day: stamp % 7)
            if !row.isNull && shape[DailyTrade.weekday(week: stamp / 7, day: stamp % 7)] > 0 {
                let soldOut = max(0, row["so"].int)
                rows.append((stamp, Int(max(0, row["u"].double).rounded()), row["x"].isNull ? nil : max(0, row["x"].int - soldOut), soldOut))
            }
            stamp -= 1
        }
        guard let last = rows.first else { return nil }
        var sums = Array(repeating: 0.0, count: 24)
        for r in rows {
            for (h, n) in spread(r.units, w).enumerated() { sums[h] += Double(n) }
        }
        let tradingDays = Double(max(1, shape.filter { $0 > 0 }.count))
        let shifts = covered(shifts(s, co, p, tradingDays: tradingDays), co, p)
        return CustomerHours(openFrom: p.from, openTo: p.to, daysAgo: now - last.stamp, lastDay: spread(last.units, w), average: sums.map { $0 / Double(rows.count) },
                             daysAveraged: rows.count, served: last.units, turnedAway: last.away, soldOut: last.soldOut, theyWait: DailyTrade.keepShare(bd, shape) > 0,
                             staffByHour: covered(shifts.byHour, total: shifts.total, co, p), staffTotal: shifts.total)
    }

    static func covered(_ byHour: [Int], total: Int, _ co: Company, _ p: Profile) -> [Int] {
        guard total > 0, co.managerID != nil || co.ownerHours > 0 else { return byHour }
        var out = byHour
        for h in max(0, p.from)..<min(24, max(p.from, p.to)) where out[h] == 0 { out[h] = 1 }
        return out
    }

    private static func covered(_ crew: (byHour: [Int], total: Int), _ co: Company, _ p: Profile) -> (byHour: [Int], total: Int) {
        guard co.managerID != nil || co.ownerHours > 0 else { return crew }
        var byHour = crew.byHour
        var filled = false
        for h in p.from..<p.to where h >= 0 && h < 24 && byHour[h] == 0 {
            byHour[h] = 1
            filled = true
        }
        return (byHour, filled ? max(1, crew.total) : crew.total)
    }
}
