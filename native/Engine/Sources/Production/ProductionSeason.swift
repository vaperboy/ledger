public enum ProductionSeason: String, Codable, Sendable, CaseIterable {
    case spring, summer, autumn, winter

    public static let weeksPerYear = 52

    public init(week: Int) {
        let weekOfYear = ((week % Self.weeksPerYear) + Self.weeksPerYear) % Self.weeksPerYear
        self = Self.allCases[weekOfYear * Self.allCases.count / Self.weeksPerYear]
    }

    public var index: Int { Self.allCases.firstIndex(of: self) ?? 0 }
}
