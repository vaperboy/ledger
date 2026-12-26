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

struct BonusTrackSummary: Equatable, Sendable {
    let reached: Int
    let ready: Int
    let xpIntoStep: Int
    let xpPerStep: Int
    let progress: Double
    let prize: String
    let next: String

    init(pass: SeasonPass, premium: Bool) {
        reached = pass.bonusReached
        ready = pass.bonusReady
        xpIntoStep = pass.bonusIntoStep
        xpPerStep = SeasonBonusTrack.xpPerStep
        progress = pass.bonusProgress
        prize = Self.text(pass.bonusPrize(premium: premium))
        next = Self.text(SeasonBonusTrack.prize(step: pass.bonusReached + 1, premium: premium))
    }

    static func text(_ p: SeasonBonusTrack.Prize) -> String {
        var parts: [String] = []
        if p.gold > 0 { parts.append("\(p.gold) gold") }
        if p.boxes > 0 { parts.append(p.boxes == 1 ? "1 box" : "\(p.boxes) boxes") }
        return parts.joined(separator: " and ")
    }
}

struct SeasonSummary: ScreenSummary {
    let season: Int
    let name: String
    let daysLeft: Int
    let tier: Int
    let xpIntoTier: Int
    let xpPerTier: Int
    let tierCount: Int
    let markerPosition: Double
    let premium: Bool
    let ready: Int
    let ending: String?
    let settled: String?
    let nodes: [TierNode]
    let collection: [SeasonReward]
    let bonus: BonusTrackSummary?

    static func make(pass: SeasonPass, premium: Bool, today: Int, settled: String?) -> SeasonSummary {
        let left: Int = pass.daysLeft(today: today)
        let ending: String? = pass.endingNote(today: today, isPlus: premium)
        let nodes: [TierNode] = (1...SeasonPass.tierCount).map { (t: Int) -> TierNode in
            TierNode(id: t, free: node(pass, .free, t, premium), premium: node(pass, .premium, t, premium))
        }
        let hidden: Set<SeasonReward.Kind> = [.box, .gold, .profileCard, .companyCard, .artifact, .xp]
        return SeasonSummary(
            season: pass.seasonNumber,
            name: SeasonCatalog.all.first { (d: SeasonDef) -> Bool in d.number == pass.seasonNumber }?.name ?? "Season \(pass.seasonNumber)",
            daysLeft: left,
            tier: pass.tier,
            xpIntoTier: pass.xpIntoTier,
            xpPerTier: SeasonPass.xpPerTier,
            tierCount: SeasonPass.tierCount,
            markerPosition: pass.isComplete ? Double(SeasonPass.tierCount) : Double(pass.tier) + pass.tierProgress,
            premium: premium,
            ready: pass.claimableCount(isPlus: premium),
            ending: ending,
            settled: ending == nil ? settled : nil,
            nodes: nodes,
            collection: SeasonRewards.all.filter { pass.owned.contains($0.id) && !hidden.contains($0.kind) },
            bonus: pass.isComplete ? BonusTrackSummary(pass: pass, premium: premium) : nil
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
        let waits: Bool = state != .claimed && !GoldCosmetics.isDrawn(r.id)
        return NodeReward(title: waits ? "New drawing coming" : r.title, item: Unlockable(r), state: state, skin: MBSkinCatalog.item(r.id))
    }
}
