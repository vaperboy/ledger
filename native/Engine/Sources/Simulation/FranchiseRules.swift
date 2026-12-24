import Foundation
import GameCore
import Businesses

public struct FranchiseRules: Equatable, Sendable {
    public var ways: [String]
    public var channels: [String]?
    public var requiredAdShare: Double
}

public extension GameEngine {
    func franchiseRules(brandID: String) -> FranchiseRules? {
        guard let b = franchiseBrand(brandID), let bd = data.catalog[b.tradeID] else { return nil }
        let fixed = FranchiseStandards.knobStandards(brand: b, trade: bd)
        let ways = bd.knobs.filter { fixed[$0.id] != nil }.map { k in "\(k.name): \(k.options[min(k.options.count - 1, max(0, fixed[k.id] ?? 0))].name)" }
        let local = FranchiseStandards.localMarketing(brand: b) ?? .null
        let channels = local["ch"].isNull ? nil : local["ch"].array.map { id in marketing.channels[id.string]?.name ?? id.string }
        return FranchiseRules(ways: ways, channels: channels, requiredAdShare: local["req"].double)
    }
}
