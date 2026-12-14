import GameCore

public struct VentureIncomeTax: Sendable {
    public struct Bracket: Sendable {
        public var upTo: Double?
        public var rate: Double

        public init(upTo: Double?, rate: Double) {
            self.upTo = upTo
            self.rate = rate
        }
    }

    public var taxOnProfit: @Sendable (Double) -> Double

    public init(taxOnProfit: @escaping @Sendable (Double) -> Double) {
        self.taxOnProfit = taxOnProfit
    }

    public init(flatRate: Double) {
        self.init { max(0, $0) * flatRate }
    }

    public init(brackets: [Bracket]) {
        self.init { profit in
            var remaining = max(0, profit)
            var floor = 0.0
            var tax = 0.0
            for bracket in brackets where remaining > 0 {
                let width = bracket.upTo.map { $0 - floor } ?? remaining
                let taxed = min(remaining, width)
                tax += taxed * bracket.rate
                remaining -= taxed
                floor += taxed
            }
            return tax
        }
    }
}
