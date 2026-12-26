import Foundation

public enum LeaseTerms {
    public static let weeksPerYear = 52.0
    public static let monthsPerYear = 12.0

    public static func weekly(monthly: Double) -> Double { monthly * monthsPerYear / weeksPerYear }
    public static func monthly(weekly: Double) -> Double { weekly * weeksPerYear / monthsPerYear }
    public static func weeks(months: Int) -> Int { Int(saturating: (Double(months) * weeksPerYear / monthsPerYear).rounded()) }
}
