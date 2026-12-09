import PlayerMarket

public enum PriceSetting {
    static let edgeMargin = 0.01

    public static func clampedToBand(_ price: Double, reference: Double) -> Double {
        let bounds = PriceBand.range(reference: reference)
        let low = bounds.lowerBound * (1 + edgeMargin)
        let high = bounds.upperBound * (1 - edgeMargin)
        let clamped = min(high, max(low, price))
        let rounded = CentRounding.cents(clamped)
        return PriceBand.contains(rounded, reference: reference) ? rounded : clamped
    }

    public static func fair(reference: Double, temperament: Temperament, jitter: Double = 0) -> Double {
        clampedToBand(reference * (1 + temperament.priceNudge + jitter), reference: reference)
    }

    public static func undercut(reference: Double, rivalLowest: Double?, temperament: Temperament, jitter: Double = 0) -> Double {
        let fairPrice = fair(reference: reference, temperament: temperament, jitter: jitter)
        let anchor = rivalLowest ?? reference
        let target = min(fairPrice, anchor * (1 - temperament.undercutShare))
        return clampedToBand(target, reference: reference)
    }

    public static func nudged(value: Double, reference: Double, temperament: Temperament, jitter: Double = 0) -> Double {
        clampedToBand(value * (1 + temperament.priceNudge + jitter), reference: reference)
    }
}
