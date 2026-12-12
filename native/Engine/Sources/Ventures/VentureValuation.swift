import GameCore

public enum VentureValuation {
    public static func netAssetValue(venture: Venture, marketValues: [AssetRef: Double]) -> Double {
        guard venture.status != .closed else { return 0 }
        let assets = venture.holdings.reduce(0) { $0 + (marketValues[$1.ref] ?? $1.bookValue) }
        return venture.cash + assets + (venture.company?.bookValue ?? 0) - venture.debts
    }

    public static func valuePerShare(venture: Venture, marketValues: [AssetRef: Double]) -> Double {
        let total = venture.capTable.totalShares
        guard total > 0 else { return 0 }
        return max(0, netAssetValue(venture: venture, marketValues: marketValues)) / Double(total)
    }

    public static func stakeValue(venture: Venture, owner: OwnerRef, marketValues: [AssetRef: Double]) -> Double {
        valuePerShare(venture: venture, marketValues: marketValues) * Double(venture.capTable.shares(of: owner))
    }
}
