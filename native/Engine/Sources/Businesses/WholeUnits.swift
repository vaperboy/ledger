import Foundation
import GameCore

public enum WholeUnits {
    static let measuredUnits: Set<String> = ["litre", "tonne", "MWh", "barrel"]
    static let carryKey = "unitCarry"

    public static func isMeasured(_ bd: Trade) -> Bool { measuredUnits.contains(bd.unit) }

    static func settle(_ co: inout Company, units: Double) -> Double {
        let total = units + co.num(carryKey)
        let whole = max(0, total.rounded(.down))
        co.set(carryKey, total - whole)
        return whole
    }
}
