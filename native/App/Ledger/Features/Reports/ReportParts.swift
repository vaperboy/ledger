import SwiftUI
import Countries
import Simulation

struct ReportFormat {
    var short: (Double) -> String
    var money: (Double) -> String

    func signed(_ v: Double) -> String { abs(v) < 0.5 ? short(0) : (v > 0 ? "+" : "−") + short(abs(v)) }

    func percent(_ share: Double?) -> String {
        guard let s = share, abs(s) < 10 else { return "–" }
        let p = s * 100
        if abs(p) < 0.05 { return "0%" }
        let text = abs(p) < 10 ? String(format: "%.1f%%", abs(p)) : String(format: "%.0f%%", abs(p))
        return (p > 0 ? "+" : "−") + text
    }

    func count(_ v: Double) -> String { Currency.grouped(v).replacingOccurrences(of: "\u{00A0}", with: ",") }
    func share(_ v: Double?) -> String { v.map { String(format: "%.0f%%", $0 * 100) } ?? "–" }
}
