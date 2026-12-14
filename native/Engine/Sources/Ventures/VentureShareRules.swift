import GameCore

public enum VentureShareRules {
    public static let lowestBandFactor = 0.5
    public static let highestBandFactor = 2.0
    public static let spread = 0.05
    public static let issueShareLimit = 0.2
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
        let floor = buyBand(for: venture)?.lowerBound ?? 0
        return max(fairValue(for: venture) * (1 + premium), floor)
    }

    public static func investorLimit(for venture: Venture, investor: String, seed: Int, week: Int) -> Double? {
        let fair = fairValue(for: venture)
        guard fair > 0 else { return nil }
        let draw = HashedRandom.first("\(seed):vbuy:\(venture.id.rawValue):\(investor):\(week)")
        let discount = lowestInvestorDiscount + (highestInvestorDiscount - lowestInvestorDiscount) * draw
        let limit = fair * (1 - discount)
        guard let ceiling = sellBand(for: venture)?.upperBound else { return limit }
        return min(limit, ceiling)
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

    public static func buyBand(for venture: Venture) -> ClosedRange<Double>? {
        guard let band = allowedPrices(for: venture) else { return nil }
        let floor = venture.priceAnchor * (1 + spread)
        return min(max(band.lowerBound, floor), band.upperBound)...band.upperBound
    }

    public static func sellBand(for venture: Venture) -> ClosedRange<Double>? {
        guard let band = allowedPrices(for: venture) else { return nil }
        let ceiling = venture.priceAnchor * (1 - spread)
        return band.lowerBound...max(min(band.upperBound, ceiling), band.lowerBound)
    }

    public static func isBuyPriceAllowed(_ price: Double, for venture: Venture) -> Bool {
        guard price > 0 else { return false }
        guard let band = buyBand(for: venture) else { return true }
        return price >= band.lowerBound - 1e-9 && price <= band.upperBound + 1e-9
    }

    public static func isSellPriceAllowed(_ price: Double, for venture: Venture) -> Bool {
        guard price > 0 else { return false }
        guard let band = sellBand(for: venture) else { return true }
        return price >= band.lowerBound - 1e-9 && price <= band.upperBound + 1e-9
    }
}
