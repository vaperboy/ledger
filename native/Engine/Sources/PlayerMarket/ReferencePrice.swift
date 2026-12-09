public enum ReferencePrice {
    public static let window = 20
    public static let minimumTrades = 3

    public static func resolve(trades: [TradeRecord], countryCode: String, subject: ReferenceSubject, basePrice: Double) -> Double {
        let recent = trades
            .filter { $0.countryCode == countryCode && $0.subject == subject }
            .suffix(window)
            .map(\.unitPrice)
        guard recent.count >= minimumTrades else { return basePrice }
        return median(recent)
    }

    static func median(_ values: [Double]) -> Double {
        let sorted = values.sorted()
        let middle = sorted.count / 2
        if sorted.count % 2 == 1 { return sorted[middle] }
        return (sorted[middle - 1] + sorted[middle]) / 2
    }
}
