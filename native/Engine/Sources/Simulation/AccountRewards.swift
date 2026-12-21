import Foundation
import GameCore

public extension Rewards {
    @discardableResult
    static func loginDay(_ s: inout GameState, today: Int, streakDay: Int) -> RewardGrant? {
        let reward: LoginReward = LoginStreakRules.reward(day: streakDay)
        return grant(&s, source: .streak, key: String(today), gold: reward.gold, boxes: reward.boxes)
    }

    @discardableResult
    static func raceWeek(_ s: inout GameState, week: Int, gold: Int) -> RewardGrant? {
        guard gold > 0 else { return nil }
        return grant(&s, source: .race, key: String(week), gold: gold)
    }

    @discardableResult
    static func seasonTier(_ s: inout GameState, season: Int, track: SeasonPass.Track, tier: Int, reward: SeasonReward) -> RewardGrant? {
        guard reward.kind == .gold || reward.kind == .box else { return nil }
        let key: String = "\(season)|\(SeasonPass.key(track, tier))"
        return grant(&s, source: .season, key: key,
                     gold: reward.kind == .gold ? reward.amount : 0, boxes: reward.kind == .box ? reward.amount : 0)
    }

    @discardableResult
    static func seasonBonus(_ s: inout GameState, season: Int, after: Int, through: Int, premium: Bool) -> RewardGrant? {
        guard through > after else { return nil }
        var total: RewardGrant = RewardGrant(xp: 0, gold: 0)
        var paidAny: Bool = false
        for step in (after + 1)...through {
            let prize: SeasonBonusTrack.Prize = SeasonBonusTrack.prize(step: step, premium: premium)
            guard let paid = grant(&s, source: .seasonBonus, key: "\(season)|\(step)", gold: prize.gold, boxes: prize.boxes) else { continue }
            total.gold += paid.gold
            total.boxes += paid.boxes
            paidAny = true
        }
        return paidAny ? total : nil
    }
}

public enum AccountReward: Equatable, Sendable {
    case loginDay(today: Int, streakDay: Int)
    case raceWeek(week: Int, gold: Int)
    case seasonTier(season: Int, track: SeasonPass.Track, tier: Int, reward: SeasonReward)
    case seasonBonus(season: Int, after: Int, through: Int, premium: Bool)
}

public extension GameEngine {
    @discardableResult
    mutating func pay(_ reward: AccountReward) -> RewardGrant? {
        var out: RewardGrant?
        update { s, _, _ in
            switch reward {
            case .loginDay(let today, let streakDay): out = Rewards.loginDay(&s, today: today, streakDay: streakDay)
            case .raceWeek(let week, let gold): out = Rewards.raceWeek(&s, week: week, gold: gold)
            case .seasonTier(let season, let track, let tier, let r): out = Rewards.seasonTier(&s, season: season, track: track, tier: tier, reward: r)
            case .seasonBonus(let season, let after, let through, let premium): out = Rewards.seasonBonus(&s, season: season, after: after, through: through, premium: premium)
            }
        }
        return out
    }
}
