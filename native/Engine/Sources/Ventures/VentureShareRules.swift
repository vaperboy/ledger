public enum VentureShareRules {
    public static let lowestBandFactor = 0.5
    public static let highestBandFactor = 2.0

    public static func allowedPrices(for venture: Venture) -> ClosedRange<Double>? {
        guard !venture.listedOnExchange else { return nil }
        let anchor = venture.priceAnchor
        return (anchor * lowestBandFactor)...(anchor * highestBandFactor)
    }

    public static func isPriceAllowed(_ price: Double, for venture: Venture) -> Bool {
        guard price > 0 else { return false }
        guard let band = allowedPrices(for: venture) else { return true }
        let epsilon = 1e-9
        return price >= band.lowerBound - epsilon && price <= band.upperBound + epsilon
    }
}
