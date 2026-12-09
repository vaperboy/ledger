public struct Temperament: Equatable, Codable, Sendable {
    public var boldness: Double

    public init(boldness: Double) {
        self.boldness = min(1, max(0, boldness))
    }

    public static let cautious = Temperament(boldness: 0)
    public static let balanced = Temperament(boldness: 0.5)
    public static let bold = Temperament(boldness: 1)

    public var priceNudge: Double { 0.03 - 0.06 * boldness }

    public var stockCoverWeeks: Int { 2 + Int((boldness * 4).rounded()) }

    public var undercutShare: Double { 0.02 + 0.06 * boldness }

    public var restockCeiling: Double { 0.9 + 0.09 * boldness }

    public var cashReserveShare: Double { 0.3 - 0.2 * boldness }

    public var leaseTermMonths: Int { boldness < 0.5 ? 12 : 6 }
}
