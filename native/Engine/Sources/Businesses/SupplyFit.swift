import Foundation
import GameCore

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
