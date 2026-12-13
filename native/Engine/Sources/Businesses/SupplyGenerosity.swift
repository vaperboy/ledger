import Foundation

public enum SupplyGenerosity: String, CaseIterable, Identifiable, Equatable, Sendable {
    case lean, normal, generous

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .lean: return "Lean"
        case .normal: return "Normal"
        case .generous: return "Generous"
        }
    }

    public var level: Int {
        switch self {
        case .lean: return 0
        case .normal: return 1
        case .generous: return 2
        }
    }

    public init(level: Int) {
        self = level <= 0 ? .lean : level >= 2 ? .generous : .normal
    }

    public static func of(_ raw: String) -> SupplyGenerosity { SupplyGenerosity(rawValue: raw) ?? .normal }

    public func weeklyCap(need: Double) -> Int {
        max(1, Int((max(1, need) * SupplierRules.orderCap(self)).rounded(.up)))
    }
}
