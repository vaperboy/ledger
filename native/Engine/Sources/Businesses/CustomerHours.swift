import Foundation
import GameCore

public struct CrewShift: Equatable, Sendable, Identifiable {
    public var id: Int
    public var from: Int
    public var to: Int
}

public struct HireEffect: Equatable, Sendable {
    public var gaveUp: Int?
    public var stillGiveUp: Int?
    public var profitADay: Double?

    public init(gaveUp: Int?, stillGiveUp: Int?, profitADay: Double?) {
        self.gaveUp = gaveUp
        self.stillGiveUp = stillGiveUp
        self.profitADay = profitADay
    }
}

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
    public var turnedAwayADay: Int? = nil
    public var weights: [Double] = Array(repeating: 0, count: 24)

    public init(openFrom: Int, openTo: Int, daysAgo: Int, lastDay: [Int], average: [Double], daysAveraged: Int, served: Int, turnedAway: Int?, soldOut: Int,
                theyWait: Bool, staffByHour: [Int], staffTotal: Int, turnedAwayADay: Int? = nil, weights: [Double] = Array(repeating: 0, count: 24)) {
        self.openFrom = openFrom
        self.openTo = openTo
        self.daysAgo = daysAgo
        self.lastDay = lastDay
        self.average = average
        self.daysAveraged = daysAveraged
        self.served = served
        self.turnedAway = turnedAway
        self.soldOut = soldOut
        self.theyWait = theyWait
        self.staffByHour = staffByHour
        self.staffTotal = staffTotal
        self.turnedAwayADay = turnedAwayADay
        self.weights = weights
    }

    public func spread(_ total: Int) -> [Int] { LivingWorld.spread(total, weights) }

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
                rows.append((stamp, Int(saturating: max(0, row["u"].double).rounded()), row["x"].isNull ? nil : max(0, row["x"].int - soldOut), soldOut))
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
        let away: [Int] = rows.compactMap { $0.away }
        let awayADay: Int? = away.isEmpty ? nil : Int((Double(away.reduce(0, +)) / Double(away.count)).rounded())
        return CustomerHours(openFrom: p.from, openTo: p.to, daysAgo: now - last.stamp, lastDay: spread(last.units, w), average: sums.map { $0 / Double(rows.count) },
                             daysAveraged: rows.count, served: last.units, turnedAway: last.away, soldOut: last.soldOut, theyWait: DailyTrade.keepShare(bd, shape) > 0,
                             staffByHour: shifts.byHour, staffTotal: shifts.total, turnedAwayADay: awayADay, weights: w)
    }

    public static func crewShifts(_ s: GameState, _ data: GameData, companyID: Int) -> [CrewShift] {
        guard let co = s.company(companyID), co.status == .open, let bd = data.catalog[co.type], DailyTrade.tradesDaily(co, bd), DailyTrade.servesWalkIns(bd) else { return [] }
        let shape = DailyTrade.shape(bd)
        return crewShifts(s, co, profile(shape), tradingDays: Double(max(1, shape.filter { $0 > 0 }.count)))
    }

    public static func customersADay(_ s: GameState, _ data: GameData, companyID: Int, adding role: String) -> Int? {
        var with = s
        var member = StaffMember(raw: [:])
        member.id = -1
        member.role = role
        with.hireStaff(member, intoBusiness: companyID)
        return customersADay(with, data, companyID: companyID)
    }

    public static func hireEffect(_ s: GameState, _ data: GameData, companyID: Int, before: GameState) -> HireEffect {
        let gaveUp = customerHours(before, data, companyID: companyID)?.turnedAway
        var still: Int?
        if let gaveUp, let was = customersADay(before, data, companyID: companyID), let now = customersADay(s, data, companyID: companyID) {
            still = max(0, gaveUp - max(0, now - was))
        }
        let week = WeekEstimate.gain(from: before, to: s, companyID: companyID, data: data)
        return HireEffect(gaveUp: gaveUp, stillGiveUp: still, profitADay: week.map { ($0 / 7).rounded() })
    }

    public static func customersADay(_ s: GameState, _ data: GameData, companyID: Int) -> Int? {
        guard let co = s.company(companyID), co.status == .open, let bd = data.catalog[co.type], DailyTrade.tradesDaily(co, bd), DailyTrade.servesWalkIns(bd),
              DailyTrade.kind(bd) != .goods || DailyTrade.servedFamilies.contains(bd.family) else { return nil }
        let days = Double(max(1, DailyTrade.shape(bd).filter { $0 > 0 }.count))
        return Int(CapacityModel.compute(co, bd, World(state: s, data: data)).capacity / days)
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
