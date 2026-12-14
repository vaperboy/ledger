import GameCore

public enum VentureShareRules {
    public static let lowestBandFactor = 0.5
    public static let highestBandFactor = 2.0
    public static let lowestSellerPremium = 0.01
    public static let highestSellerPremium = 0.05
    public static let lowestInvestorDiscount = 0.01
    public static let highestInvestorDiscount = 0.05
    public static let priceTolerance = 1e-9

    public static func fairValue(for venture: Venture) -> Double {
        max(0, venture.bookValuePerShare)
    }

    public static func sellerPrice(for venture: Venture, holder: OwnerRef, seed: Int, week: Int) -> Double {
        let draw = HashedRandom.first("\(seed):vsell:\(venture.id.rawValue):\(holder):\(week)")
        let premium = lowestSellerPremium + (highestSellerPremium - lowestSellerPremium) * draw
        let floor = allowedPrices(for: venture)?.lowerBound ?? 0
        return max(fairValue(for: venture) * (1 + premium), floor)
    }

    public static func investorLimit(for venture: Venture, investor: String, seed: Int, week: Int) -> Double? {
        let fair = fairValue(for: venture)
        guard fair > 0 else { return nil }
        let draw = HashedRandom.first("\(seed):vbuy:\(venture.id.rawValue):\(investor):\(week)")
        let discount = lowestInvestorDiscount + (highestInvestorDiscount - lowestInvestorDiscount) * draw
        return fair * (1 - discount)
    }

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
