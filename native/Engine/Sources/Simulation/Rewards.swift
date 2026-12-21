import Foundation
import GameCore

public enum Rewards {
    @discardableResult
    public static func grant(_ s: inout GameState, source: RewardSource, key: String, xp: Int = 0, gold: Int = 0, boxes: Int = 0, play: Bool = false) -> RewardGrant? {
        guard RewardLedger.claim(&s, source: source, key: key) else { return nil }
        PlayerLevel.award(&s, xp, play: play)
        return RewardGrant(xp: max(0, xp), gold: max(0, gold), boxes: max(0, boxes))
    }
}
