public struct TradeRecord: Equatable, Codable, Sendable {
    public var countryCode: String
    public var subject: ReferenceSubject
    public var unitPrice: Double
    public var day: Int

    public init(countryCode: String, subject: ReferenceSubject, unitPrice: Double, day: Int) {
        self.countryCode = countryCode
        self.subject = subject
        self.unitPrice = unitPrice
        self.day = day
    }
}
