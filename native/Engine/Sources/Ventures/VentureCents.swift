public enum VentureCents {
    static let maximumCents = 9e17

    public static func cents(_ amount: Double) -> Int {
        guard amount.isFinite else { return 0 }
        return Int(max(-maximumCents, min(maximumCents, (amount * 100).rounded())))
    }

    public static func amount(_ cents: Int) -> Double {
        Double(cents) / 100
    }

    public static func rounded(_ amount: Double) -> Double {
        self.amount(cents(amount))
    }

    public static func split(total: Int, weights: [Int]) -> [Int] {
        let weightSum = weights.reduce(0, +)
        guard weightSum > 0, total > 0 else { return weights.map { _ in 0 } }
        var parts: [Int] = []
        var remainders: [Int] = []
        let whole = total / weightSum
        let left = total % weightSum
        for weight in weights {
            let product = left.multipliedFullWidth(by: weight)
            let division = weightSum.dividingFullWidth(product)
            parts.append(whole * weight + division.quotient)
            remainders.append(division.remainder)
        }
        var shortfall = total - parts.reduce(0, +)
        let order = remainders.indices.sorted { remainders[$0] != remainders[$1] ? remainders[$0] > remainders[$1] : $0 < $1 }
        for index in order where shortfall > 0 && weights[index] > 0 {
            parts[index] += 1
            shortfall -= 1
        }
        return parts
    }
}
