public struct ProductionWorker: Codable, Sendable, Equatable {
    public var id: Int
    public var hourlyWage: Double

    public init(id: Int, hourlyWage: Double) {
        self.id = id
        self.hourlyWage = hourlyWage
    }
}
