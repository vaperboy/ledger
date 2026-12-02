import Foundation
import Simulation

enum NodeState: Equatable, Sendable { case claimed, ready, reached, locked, premiumLocked }

struct NodeReward: Equatable, @unchecked Sendable {
    let title: String
    let item: Unlockable
    let state: NodeState
    var skin: MBSkinItem? = nil

    static func == (a: NodeReward, b: NodeReward) -> Bool { a.title == b.title && a.state == b.state }
}

struct TierNode: Equatable, Identifiable, Sendable {
    let id: Int
    let free: NodeReward?
    let premium: NodeReward?
}

struct SeasonSummary: ScreenSummary {
    let season: Int
    let daysLeft: Int
    let tier: Int
    let xpIntoTier: Int
    let xpPerTier: Int
    let tierCount: Int
    let markerPosition: Double
    let premium: Bool
    let ready: Int
    let ending: String?
    let missed: String?
    let nodes: [TierNode]
    let collection: [SeasonReward]

    static func make(pass: SeasonPass, premium: Bool, today: Int) -> SeasonSummary {
        let left: Int = pass.daysLeft(today: today)
        let ending: String? = pass.endingNote(today: today, isPlus: premium)
        let missed: String? = ending == nil && left > SeasonPass.seasonDays - 7 ? pass.missedNote : nil
        let nodes: [TierNode] = (1...SeasonPass.tierCount).map { (t: Int) -> TierNode in
            TierNode(id: t, free: node(pass, .free, t, premium), premium: node(pass, .premium, t, premium))
        }
        let hidden: Set<SeasonReward.Kind> = [.box, .gold, .profileCard, .companyCard, .artifact, .xp]
        return SeasonSummary(
            season: pass.seasonNumber,
            daysLeft: left,
            tier: pass.tier,
            xpIntoTier: pass.xpIntoTier,
            xpPerTier: SeasonPass.xpPerTier,
            tierCount: SeasonPass.tierCount,
            markerPosition: pass.isComplete ? Double(SeasonPass.tierCount) : Double(pass.tier) + pass.tierProgress,
            premium: premium,
            ready: pass.claimableCount(isPlus: premium),
            ending: ending,
            missed: missed,
            nodes: nodes,
            collection: SeasonRewards.all.filter { pass.owned.contains($0.id) && !hidden.contains($0.kind) }
        )
    }

    private static func node(_ pass: SeasonPass, _ track: SeasonPass.Track, _ t: Int, _ premium: Bool) -> NodeReward? {
        guard let r = pass.reward(track, tier: t) else { return nil }
        let state: NodeState
        if pass.isClaimed(track, tier: t) { state = .claimed }
        else if pass.canClaim(track, tier: t, isPlus: premium) { state = .ready }
        else if track == .premium && !premium { state = .premiumLocked }
        else if t <= pass.tier { state = .reached }
        else { state = .locked }
        return NodeReward(title: r.title, item: Unlockable(r), state: state, skin: MBSkinCatalog.item(r.id))
    }
}
