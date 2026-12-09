public enum UsedPrice {
    public static let resaleFactor = 0.78
    public static let yearlyRetention = 0.86
    public static let maximumAgeYears = 30

    public static func fromBase(_ basePrice: Double, ageYears: Int) -> Double {
        let age = min(max(ageYears, 0), maximumAgeYears)
        var price = basePrice * resaleFactor
        for _ in 0..<age { price *= yearlyRetention }
        return price
    }
}
