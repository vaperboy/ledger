public enum ReferencePrice {
    public static let window = 20
    public static let minimumTrades = 3

    public static func resolve(trades: [TradeRecord], countryCode: String, subject: ReferenceSubject, basePrice: Double, ageYears: Int = 0) -> Double {
        if case .good = subject { return basePrice }
        let recent = trades
            .filter { $0.countryCode == countryCode && $0.subject == subject }
            .suffix(window)
            .map(\.unitPrice)
        guard recent.count >= minimumTrades else { return fallback(subject: subject, basePrice: basePrice, ageYears: ageYears) }
        return median(recent)
    }

    private static func fallback(subject: ReferenceSubject, basePrice: Double, ageYears: Int) -> Double {
        if case .model = subject { return UsedPrice.fromBase(basePrice, ageYears: ageYears) }
        return basePrice
    }

    static func median(_ values: [Double]) -> Double {
        let sorted = values.sorted()
        let middle = sorted.count / 2
        if sorted.count % 2 == 1 { return sorted[middle] }
        return (sorted[middle - 1] + sorted[middle]) / 2
    }
}
