import Foundation
import Countries

struct MBMoneyParts: Equatable {
    var sign: String
    var symbol: String
    var digits: String
    var suffix: String
    var spoken: String
    var symbolTrails: Bool

    var text: String {
        symbolTrails ? sign + digits + suffix + (symbol.hasPrefix("\u{00A0}") ? "" : "\u{00A0}") + symbol : sign + symbol + digits + suffix
    }
}

enum MBMoneyFormat {
    typealias Parts = MBMoneyParts

    static func priceDecimals(_ value: Double, _ cur: Currency) -> Int {
        abs(value / cur.rate) < 100 ? 2 : 0
    }

    static func price(_ value: Double, _ cur: Currency) -> Parts {
        var p = parts(value, currency: cur, signed: false, short: false)
        guard priceDecimals(value, cur) == 2 else { return p }
        let local = value / cur.rate
        let symbol = cur.country.currencySymbol
        let behind = symbolTrails(symbol)
        p.sign = local < -0.004 ? "\u{2212}" : ""
        p.symbol = behind ? "\u{00A0}" + symbol : symbol
        p.digits = NumberStyle.home.number(abs(local), decimals: 2)
        p.suffix = ""
        p.symbolTrails = behind
        return p
    }

    static func symbolTrails(_ symbol: String) -> Bool {
        (symbol.count == 3 && symbol.allSatisfy { $0.isUppercase && $0.isASCII }) || symbol == "kr" || symbol == "z\u{0142}"
    }

    static func placed(_ number: String, symbol: String) -> String {
        if symbol.isEmpty { return number }
        let sign: String = number.hasPrefix("\u{2212}") ? "\u{2212}" : ""
        let body: String = sign.isEmpty ? number : String(number.dropFirst())
        return symbolTrails(symbol) ? sign + body + "\u{00A0}" + symbol : sign + symbol + body
    }

    static func amount(_ value: Double, symbol: String) -> String {
        placed((value < 0 ? "\u{2212}" : "") + NumberStyle.home.grouped(abs(value)), symbol: symbol)
    }

    static let words: [String: String] = [
        "GBP": "pounds", "EUR": "euros", "USD": "dollars", "CAD": "Canadian dollars",
        "AUD": "Australian dollars", "SGD": "Singapore dollars", "JPY": "yen", "KRW": "won",
        "CHF": "francs", "SEK": "kronor", "NOK": "kroner", "DKK": "kroner", "PLN": "zloty",
        "MXN": "pesos", "BRL": "reais", "AED": "dirhams"
    ]

    static func parts(_ amount: Double, currency: Currency, signed: Bool, short: Bool) -> MBMoneyParts {
        let magnitude = abs(amount)
        var text = short ? currency.compact(magnitude) : currency.amount(magnitude)
        let symbol = currency.country.currencySymbol

        let showsNothing: Bool = !text.contains { ("1"..."9").contains($0) }
        let sign: String
        if showsNothing { sign = "" }
        else if signed { sign = amount > 0 ? "+" : amount < 0 ? "\u{2212}" : "" }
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
        let grouped = NumberStyle.home.grouped(magnitude / currency.rate)
        var spoken = grouped + " " + (words[code] ?? code)
        if showsNothing { spoken = "0 " + (words[code] ?? code) }
        else if signed && amount > 0 { spoken = "up " + spoken }
        else if amount < 0 { spoken = "down " + spoken }

        return MBMoneyParts(sign: sign, symbol: symbol, digits: text, suffix: suffix, spoken: spoken, symbolTrails: trails)
    }
}
