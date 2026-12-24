import Foundation
import GameCore
import Businesses
import LateGame

public struct NewPlayerProtectionRead: Equatable, Sendable {
    public var active: Bool
    public var daysLeft: Int
    public var endsAtLevel: Int
    public var reservedShare: Double
}

public struct GroupCostRead: Equatable, Sendable {
    public var companies: Int
    public var freeCompanies: Int
    public var rate: Double
    public var fullRate: Double
    public var rateWithOneMore: Double
    public var weeklyExtra: Double
    public var weeklyExtraWithOneMore: Double
    public var phaseDaysLeft: Int
    public var maximumRate: Double
}

public extension GameEngine {
    var newPlayerProtection: NewPlayerProtectionRead {
        let rules = LateTuning.bundled.newPlayer
        let active = state.newPlayerProtection && NewPlayerRule.isProtected(playerDay: state.lateDay, level: playerLevel.level)
        return NewPlayerProtectionRead(active: active, daysLeft: active ? rules.days - state.lateDay : 0,
                                       endsAtLevel: rules.level, reservedShare: rules.reservedShare)
    }

    var groupCost: GroupCostRead {
        let rules = LateTuning.bundled.group
        let count = state.liveCompanyCount
        let base = state.companies.filter { $0.status == .open }.reduce(0) { $0 + CompanyCosts.groupCostBase($1) }
        let phase = state.groupCostPhase
        let next = GroupCostRule.rate(companies: count + 1)
        let start = state.rest[GameState.lateKey]?["gs"]
        let daysLeft = start.map { $0.isNull ? 0 : max(0, rules.phaseDays - (state.lateDay - $0.int)) } ?? 0
        return GroupCostRead(companies: count, freeCompanies: rules.freeCompanies, rate: state.groupCostRate,
                             fullRate: GroupCostRule.rate(companies: count), rateWithOneMore: next,
                             weeklyExtra: jsRound(base * state.groupCostRate),
                             weeklyExtraWithOneMore: jsRound(base * next * phase),
                             phaseDaysLeft: daysLeft, maximumRate: rules.topRate)
    }

    mutating func sweepLateGame() {
        let level = playerLevel.level
        update { s, _, _ in s.sweepLateGame(level: level) }
    }
}
