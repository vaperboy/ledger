public enum PriceBand {
    public static let lowerFactor = 0.5
    public static let upperFactor = 2.0
    private static let tolerance = 1e-9

    public static func range(reference: Double) -> ClosedRange<Double> {
        reference * lowerFactor...reference * upperFactor
    }

    public static func contains(_ price: Double, reference: Double) -> Bool {
        let bounds = range(reference: reference)
        return price >= bounds.lowerBound - tolerance && price <= bounds.upperBound + tolerance
    }
}
