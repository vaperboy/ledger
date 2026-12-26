import Foundation
import Simulation

struct PassPiece: Identifiable {
    let id: String
    let tier: Int
    let reward: NodeReward

    static func unlockedNow(_ s: SeasonSummary) -> [PassPiece] {
        s.nodes.compactMap { (n: TierNode) -> PassPiece? in
            guard n.id <= s.tier, let p = n.premium, p.state != .claimed else { return nil }
            return PassPiece(id: "premium-\(n.id)", tier: n.id, reward: p)
        }
    }

    static func withTiers(_ s: SeasonSummary, count: Int) -> [PassPiece] {
        s.nodes.filter { (n: TierNode) -> Bool in n.id > s.tier && n.id <= s.tier + count }.flatMap { (n: TierNode) -> [PassPiece] in
            var out: [PassPiece] = []
            if let p = n.premium { out.append(PassPiece(id: "boost-premium-\(n.id)", tier: n.id, reward: p)) }
            if let f = n.free { out.append(PassPiece(id: "boost-free-\(n.id)", tier: n.id, reward: f)) }
            return out
        }
    }
}
