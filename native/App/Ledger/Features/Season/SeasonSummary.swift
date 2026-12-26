import Foundation
import GameCore
import Simulation

enum NodeState: Equatable, Sendable { case claimed, ready, reached, locked, premiumLocked }

struct NodeReward: Equatable, Sendable {
    let reward: SeasonReward
    let state: NodeState
    let drawn: Bool

    var title: String { reward.title }

    var roadTitle: String {
        guard let cut = title.range(of: ": ") else { return title }
        let short: Substring = title[cut.upperBound...]
        return short.prefix(1).uppercased() + short.dropFirst()
    }

    static func == (a: NodeReward, b: NodeReward) -> Bool { a.reward.id == b.reward.id && a.state == b.state && a.drawn == b.drawn }
}

struct TierNode: Equatable, Identifiable, Sendable {
    let id: Int
    let free: NodeReward?
    let premium: NodeReward?

    func node(_ track: SeasonPass.Track) -> NodeReward? { track == .premium ? premium : free }
}

struct PassSlot: Identifiable, Equatable, Sendable {
    let tier: Int
    let track: SeasonPass.Track
    let node: NodeReward

    var id: String { (track == .premium ? "pass-" : "free-") + String(tier) }
    var trackName: String { track == .premium ? "Pass" : "Free" }
    var isOutfit: Bool { node.reward.kind == .outfit }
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
    let premium: Bool
    let ready: Int
    let ending: String?
    let settled: String?
    let nodes: [TierNode]
    let owned: [SeasonReward]
    let bonus: BonusTrackSummary?

    var lastDays: Bool { daysLeft <= 7 }
    var complete: Bool { tier >= tierCount }
    var pointsToNext: Int { complete ? 0 : xpPerTier - xpIntoTier }
    var progress: Double { complete ? 1 : Double(xpIntoTier) / Double(max(1, xpPerTier)) }

    func slot(_ tier: Int, _ track: SeasonPass.Track) -> PassSlot? {
        nodes.first { (n: TierNode) -> Bool in n.id == tier }?.node(track).map { PassSlot(tier: tier, track: track, node: $0) }
    }

    var slots: [PassSlot] {
        nodes.flatMap { (n: TierNode) -> [PassSlot] in
            [SeasonPass.Track.premium, .free].compactMap { (k: SeasonPass.Track) -> PassSlot? in
                n.node(k).map { PassSlot(tier: n.id, track: k, node: $0) }
            }
        }
    }

    var readySlots: [PassSlot] { slots.filter { $0.node.state == .ready } }

    var grandPrize: PassSlot? { slot(tierCount, .premium) ?? slot(tierCount, .free) }

    func outfits(_ track: SeasonPass.Track) -> [PassSlot] {
        slots.filter { $0.track == track && $0.isOutfit && $0.node.drawn }
    }

    var spotlight: PassSlot? {
        if premium {
            let ready: [PassSlot] = readySlots
            if let first = ready.first(where: { $0.isOutfit }) ?? ready.first { return first }
            return slots.first { $0.tier > tier && $0.track == .premium } ?? slots.first { $0.tier > tier }
        }
        let looks: [PassSlot] = outfits(.premium).filter { $0.node.state != .claimed }
        return looks.last { $0.tier <= tier } ?? looks.first ?? slots.first { $0.track == .premium && $0.node.state != .claimed }
    }

    static func make(pass: SeasonPass, premium: Bool, today: Int, settled: String?) -> SeasonSummary {
        let ending: String? = pass.endingNote(today: today, isPlus: premium)
        let nodes: [TierNode] = (1...SeasonPass.tierCount).map { (t: Int) -> TierNode in
            TierNode(id: t, free: node(pass, .free, t, premium), premium: node(pass, .premium, t, premium))
        }
        let hidden: Set<SeasonReward.Kind> = [.box, .gold, .profileCard, .companyCard, .artifact, .xp]
        return SeasonSummary(
            season: pass.seasonNumber,
            name: SeasonCatalog.all.first { (d: SeasonDef) -> Bool in d.number == pass.seasonNumber }?.name ?? "Season \(pass.seasonNumber)",
            daysLeft: pass.daysLeft(today: today),
            tier: pass.tier,
            xpIntoTier: pass.xpIntoTier,
            xpPerTier: SeasonPass.xpPerTier,
            tierCount: SeasonPass.tierCount,
            premium: premium,
            ready: pass.claimableCount(isPlus: premium),
            ending: ending,
            settled: ending == nil ? settled : nil,
            nodes: nodes,
            owned: SeasonRewards.all.filter { pass.owned.contains($0.id) && !hidden.contains($0.kind) },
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
        return NodeReward(reward: r, state: state, drawn: PassPicture.drawn(r.id))
    }
}

struct PassOffer: Equatable, Sendable {
    let rewards: Int
    let outfitsDrawn: Int
    let outfitsComing: Int
    let gold: Int
    let boxes: Int
    let cards: Int
    let now: Int
    let nowWithTiers: Int
    let tierWithTiers: Int

    var contents: String {
        var parts: [String] = []
        if outfitsDrawn > 0 { parts.append(outfitsDrawn == 1 ? "1 outfit" : "\(outfitsDrawn) outfits") }
        if outfitsComing > 0 { parts.append("\(outfitsComing) more being drawn") }
        if gold > 0 { parts.append("\(gold) gold") }
        if boxes > 0 { parts.append(boxes == 1 ? "1 box" : "\(boxes) boxes") }
        if cards > 0 { parts.append(cards == 1 ? "1 card" : "\(cards) cards") }
        return parts.joined(separator: " \u{00B7} ")
    }

    static func make(pass: SeasonPass, extraTiers: Int) -> PassOffer {
        let paid: [SeasonReward] = (1...SeasonPass.tierCount).compactMap { pass.reward(.premium, tier: $0) }
        let outfits: [SeasonReward] = paid.filter { $0.kind == .outfit }
        let drawn: Int = outfits.filter { PassPicture.drawn($0.id) }.count
        var boosted: SeasonPass = pass
        boosted.buyTiers(extraTiers)
        return PassOffer(rewards: paid.count, outfitsDrawn: drawn, outfitsComing: outfits.count - drawn,
                         gold: paid.filter { $0.kind == .gold }.reduce(0) { $0 + $1.amount },
                         boxes: paid.filter { $0.kind == .box }.reduce(0) { $0 + $1.amount },
                         cards: paid.filter { $0.kind == .profileCard || $0.kind == .companyCard || $0.kind == .bankCard }.count,
                         now: pass.passRewardsOpening(), nowWithTiers: boosted.passRewardsOpening(), tierWithTiers: boosted.tier)
    }
}
