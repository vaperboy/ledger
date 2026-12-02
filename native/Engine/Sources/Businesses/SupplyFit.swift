import Foundation
import GameCore

public enum Wholesale {
    public static let id = "wholesale"
    public static let name = "Wholesale"
    public static let priceFactor = 1.06
    public static let reliability = 0.985
    public static let quality = 0.0
    public static let rating = 4.7
    public static let capacityFactor = 4.0
    public static let load = 0.3
    public static func isWholesale(_ id: String?) -> Bool { id == Wholesale.id }
}

public enum SupplyFit: String, Equatable, Sendable {
    case fine, mayFallShort, cannot

    public static let spare = 1.2

    public var mark: String? {
        switch self {
        case .fine: return nil
        case .mayFallShort: return "May not supply enough"
        case .cannot: return "Cannot supply"
        }
    }

    public static func of(free: Double, need: Double, open: Bool = true) -> SupplyFit {
        guard open else { return .cannot }
        guard need > 0 else { return free > 0 ? .fine : .cannot }
        if free < need { return .cannot }
        return free < need * spare ? .mayFallShort : .fine
    }
}

public enum SupplyNeed {
    public static func unitValue(costIndex: Double) -> Double { 1000 * max(0.2, costIndex) }

    public static func units(weekly: Double, costIndex: Double) -> Int {
        guard weekly.isFinite, weekly > 0 else { return 1 }
        return max(1, Int(saturating: (weekly / unitValue(costIndex: costIndex)).rounded(.up)))
    }
}
