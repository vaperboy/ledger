import Foundation
import Countries
import Businesses

enum ManagerGains {
    static func total(_ actions: [ManagerAction]) -> Double? {
        let known: [Double] = actions.compactMap { (a: ManagerAction) -> Double? in a.weeklyGain }
        return known.isEmpty ? nil : known.reduce(0, +)
    }

    static func text(_ v: Double, _ cur: Currency) -> String { (v < 0 ? "\u{2212}" : "+") + cur.amount(abs(v)) }
}
