import Foundation
import GameCore

public enum Figures {
    public static func counted(_ number: Int, _ one: String, _ many: String) -> String {
        "\(number) \(number == 1 ? one : many)"
    }

    public static func percent(_ fraction: Double, decimals: Int? = nil) -> String {
        percentText(fraction, decimals: decimals, sign: "")
    }

    public static func percentChange(_ fraction: Double, decimals: Int? = nil) -> String {
        percentText(fraction, decimals: decimals, sign: "+")
    }

    public static func percentPoints(_ points: Double, decimals: Int? = nil) -> String {
        percentText(points / 100, decimals: decimals, sign: "")
    }

    static func digits(for points: Double) -> Int {
        let a: Double = abs(points)
        return a >= 10 ? 0 : a >= 1 ? 1 : 2
    }

    private static func percentText(_ fraction: Double, decimals: Int?, sign: String) -> String {
        let style: NumberStyle = NumberStyle.home
        let points: Double = (fraction.isFinite ? fraction : 0) * 100
        let places: Int = decimals ?? digits(for: points)
        let fixed: String = String(format: "%.\(places)f", abs(points))
        let isZero: Bool = (Double(fixed) ?? 0) == 0
        let lead: String = isZero ? "" : points < 0 ? "\u{2212}" : sign
        return lead + trimmedZeros(fixed, decimal: style.decimal) + style.percentGap + "%"
    }

    private static func trimmedZeros(_ fixed: String, decimal: String) -> String {
        var text: String = fixed
        if text.contains(".") {
            while text.hasSuffix("0") { text.removeLast() }
            if text.hasSuffix(".") { text.removeLast() }
        }
        return text.replacingOccurrences(of: ".", with: decimal)
    }
}
