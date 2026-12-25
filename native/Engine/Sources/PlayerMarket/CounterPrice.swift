import Foundation

public enum CounterPrice {
    public static func step(asking: Double) -> Double {
        let raw: Double = asking * 0.01
        guard raw >= 1, raw.isFinite else { return 1 }
        return pow(10, floor(log10(raw)))
    }

    public static func range(offer: Double, asking: Double) -> ClosedRange<Double>? {
        let s: Double = step(asking: asking)
        let low: Double = offer + s
        let high: Double = asking - s
        return low <= high ? low...high : nil
    }

    public static func suggested(offer: Double, asking: Double) -> Double? {
        guard let range = range(offer: offer, asking: asking) else { return nil }
        let s: Double = step(asking: asking)
        let middle: Double = ((offer + asking) / 2 / s).rounded() * s
        return min(max(middle, range.lowerBound), range.upperBound)
    }
}
