import Foundation

extension PlayerBills {
    public var wageShortfall: Double { wageShortfalls.values.reduce(0, +) }

    public func wageShortfall(of business: Int) -> Double { wageShortfalls[business] ?? 0 }

    public mutating func setWageShortfall(_ amount: Double, of business: Int) {
        if amount > 0 { wageShortfalls[business] = amount } else { wageShortfalls.removeValue(forKey: business) }
    }

    public mutating func closeWeek(cashBelowZero: Bool) {
        weeksNegative = cashBelowZero ? weeksNegative + 1 : 0
    }
}
