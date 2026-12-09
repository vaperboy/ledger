public enum DistanceGroup: String, Codable, Sendable, CaseIterable {
    case near, regional, far

    public var transitDays: Int {
        switch self {
        case .near: return 3
        case .regional: return 4
        case .far: return 5
        }
    }

    public var shippingMultiplier: Double {
        switch self {
        case .near: return 1.0
        case .regional: return 1.5
        case .far: return 2.0
        }
    }
}
