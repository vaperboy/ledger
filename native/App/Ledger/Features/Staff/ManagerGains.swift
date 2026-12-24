import Foundation
import Countries

enum ManagerGains {
    static func total(_ gains: [Double?]) -> Double? {
        let known: [Double] = gains.compactMap { (g: Double?) -> Double? in g }
        return known.isEmpty ? nil : known.reduce(0, +)
    }

    static func text(_ v: Double, _ cur: Currency) -> String { (v < 0 ? "\u{2212}" : "+") + cur.amount(abs(v)) }
}
