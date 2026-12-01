import Foundation
import Countries

/// An amount split into the runs the money view draws, plus the words VoiceOver reads.
struct MBMoneyParts: Equatable {
    var sign: String
    var symbol: String
    var digits: String
    var suffix: String
    var spoken: String
    /// True for currencies printed after the digits (kr, zł, three-letter codes).
    var symbolTrails: Bool
}

enum MBMoneyFormat {
    static let words: [String: String] = [
        "GBP": "pounds", "EUR": "euros", "USD": "dollars", "CAD": "Canadian dollars",
        "AUD": "Australian dollars", "SGD": "Singapore dollars", "JPY": "yen", "KRW": "won",
        "CHF": "francs", "SEK": "kronor", "NOK": "kroner", "DKK": "kroner", "PLN": "zloty",
        "MXN": "pesos", "BRL": "reais", "AED": "dirhams"
    ]

    static func price(_ v: Double, _ cur: Currency) -> String {
        let local: Double = v / cur.rate
        if abs(local) >= 100 { return cur.tidyDisplay(v) }
        let sy: String = cur.country.currencySymbol
        let behind: Bool = (sy.count == 3 && sy.allSatisfy { (c: Character) -> Bool in c.isUppercase && c.isASCII }) || sy == "kr" || sy == "z\u{0142}"
        let digits: String = String(format: "%.2f", abs(local))
        let sign: String = local < -0.004 ? "\u{2212}" : ""
        return behind ? sign + digits + "\u{00A0}" + sy : sign + sy + digits
    }

    static func parts(_ amount: Double, currency: Currency, signed: Bool, short: Bool) -> MBMoneyParts {
        let magnitude = abs(amount)
        var text = short ? currency.tidyShort(magnitude) : currency.tidyDisplay(magnitude)
        let symbol = currency.country.currencySymbol

        let sign: String
        if signed { sign = amount > 0 ? "+" : amount < 0 ? "\u{2212}" : "" }
        else { sign = amount < 0 ? "\u{2212}" : "" }

        var trails = false
        if text.hasPrefix(symbol) {
            text.removeFirst(symbol.count)
        } else {
            trails = true
            for gap in [" ", "\u{00A0}"] where text.hasSuffix(gap + symbol) {
                text.removeLast(symbol.count + gap.count)
                break
            }
        }

        var suffix = ""
        if short {
            for unit in ["bn", "M", "k"] where text.hasSuffix(unit) {
                suffix = unit
                text.removeLast(unit.count)
                break
            }
        }

        let code = currency.country.currencyCode
        let grouped = Currency.grouped(magnitude / currency.rate).replacingOccurrences(of: "\u{00A0}", with: ",")
        var spoken = grouped + " " + (words[code] ?? code)
        if signed && amount > 0 { spoken = "up " + spoken }
        else if amount < 0 { spoken = "down " + spoken }

        return MBMoneyParts(sign: sign, symbol: symbol, digits: text, suffix: suffix, spoken: spoken, symbolTrails: trails)
    }
}
