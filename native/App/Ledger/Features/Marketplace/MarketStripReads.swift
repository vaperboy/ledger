import Foundation
import GameCore
import Countries

enum MarketStripWords {
    static func change(_ percent: Double?) -> String? {
        guard let percent, percent != 0 else { return nil }
        return percent > 0 ? "+" + Figures.percentPoints(percent, decimals: 0) + " this month" : "Down " + Figures.percentPoints(-percent, decimals: 0) + " this month"
    }

    static func against(_ yours: Double, _ price: Double, what: String) -> String {
        guard price > 0 else { return what }
        let percent: Int = Int(((yours / price - 1) * 100).rounded())
        if percent == 0 { return what + ": at market" }
        let figure: String = Figures.percentPoints(Double(abs(percent)), decimals: 0)
        return what + (percent > 0 ? ": +" + figure : ": " + figure + " under")
    }

    static func noun(_ placeKind: String) -> String {
        switch placeKind {
        case "emptyPlot": return "plot"
        case "shopBuilding": return "shop"
        case "farm": return "farm"
        case "forest": return "forest plot"
        default: return placeKind
        }
    }

    static func sales(_ count: Int, _ one: String) -> String { count == 1 ? "1 \(one)" : "\(count) \(one)s" }

    static func place(_ s: MarketStats, rent: Bool, land: Bool, countryName: String, yours: Double?, yoursWhat: String) -> MarketStripRead {
        let base: Double = s.base ?? 0
        func money(_ mille: Double?) -> Double? { mille.map { (m: Double) -> Double in (base * m / 1000).rounded() } }
        let price: Double = money(s.price) ?? money(s.mille) ?? base
        let noun: String = Self.noun(s.kind ?? "")
        let spot: String = [s.city, s.area].compactMap { (w: String?) -> String? in w }.joined(separator: ", ")
        let what: String
        if land, let from = s.sizeFrom {
            what = sales(s.deals, rent ? "let" : "sale") + " of \(Int(from)) to \(Int(from) + 100) m\u{00B2} \(noun)s"
        } else {
            what = sales(s.deals, noun + (rent ? " let" : " sale"))
        }
        let source: String
        switch s.scope {
        case "area": source = "Average of \(what) in \(spot), last \(s.days) days."
        case "country": source = "Too few sales here. Average of \(what) in all of \(countryName), last \(s.days) days."
        default: source = "Too few recent sales for an average. This is the city's own price."
        }
        let phrase: String = rent ? "a month, average here" : (land ? "for this size here" : "for a place like this")
        return MarketStripRead(price: price, phrase: phrase, source: source, low: money(s.low), high: money(s.high), bandLow: money(s.bandLow), bandHigh: money(s.bandHigh),
                               yours: yours, yoursLabel: yours.map { (y: Double) -> String in against(y, price, what: yoursWhat) } ?? "", change: change(s.change))
    }

    static func company(_ s: MarketStats, value: Double, trade: String, countryName: String, yours: Double?, yoursWhat: String) -> MarketStripRead {
        func money(_ mille: Double?) -> Double? { mille.map { (m: Double) -> Double in (value * m / 1000).rounded() } }
        let price: Double = money(s.price) ?? money(s.mille) ?? value
        let what: String = sales(s.deals, trade.lowercased() + " sale")
        let source: String
        let whose: String = yoursWhat == "Asking" ? "this one" : "yours"
        switch s.scope {
        case "country": source = "From \(what) in \(countryName) in the last \(s.days) days, matched to what \(whose) earns."
        case "all": source = "Too few sales in \(countryName). From \(what) in all countries in the last \(s.days) days, matched to what \(whose) earns."
        default: source = "Too few recent sales for an average. This is what the company earns and owns."
        }
        return MarketStripRead(price: price, phrase: "for a \(trade.lowercased()) like this", source: source, low: money(s.low), high: money(s.high),
                               bandLow: money(s.bandLow), bandHigh: money(s.bandHigh), yours: yours,
                               yoursLabel: yours.map { (y: Double) -> String in against(y, price, what: yoursWhat) } ?? "", change: change(s.change))
    }

    static func ratio(_ s: MarketStats, value: Double, noun: String, rent: Bool, countryName: String, yours: Double?, yoursWhat: String) -> MarketStripRead {
        func money(_ mille: Double?) -> Double? { mille.map { (m: Double) -> Double in (value * m / 1000).rounded() } }
        let price: Double = money(s.price) ?? money(s.mille) ?? value
        let source: String = s.scope == "none" ? "Too few recent sales for an average. This is the value of this one."
            : "From \(sales(s.deals, noun + (rent ? " let" : " sale"))) in \(countryName) in the last \(s.days) days."
        return MarketStripRead(price: price, phrase: rent ? "a month for a place like this" : "for a \(noun) like this", source: source,
                               low: money(s.low), high: money(s.high), bandLow: money(s.bandLow), bandHigh: money(s.bandHigh), yours: yours,
                               yoursLabel: yours.map { (y: Double) -> String in against(y, price, what: yoursWhat) } ?? "", change: change(s.change))
    }

    static func amounts(_ s: MarketStats, noun: String, where place: String, yours: Double?, yoursWhat: String) -> MarketStripRead? {
        guard let price = s.price ?? s.value else { return nil }
        let source: String = s.price == nil ? "Too few recent sales for an average. This is the value of this one."
            : "Average of \(sales(s.deals, noun + " sale"))\(place) in the last \(s.days) days."
        return MarketStripRead(price: price, phrase: s.price == nil ? "what it is worth" : "average of recent sales", source: source, low: s.low, high: s.high,
                               bandLow: s.bandLow, bandHigh: s.bandHigh, yours: yours,
                               yoursLabel: yours.map { (y: Double) -> String in against(y, price, what: yoursWhat) } ?? "", change: change(s.change))
    }
}
