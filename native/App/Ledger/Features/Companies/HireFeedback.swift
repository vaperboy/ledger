import SwiftUI
import GameCore
import Countries
import Employees
import Businesses

enum HireFeedback: Equatable {
    case hired(String)
    case declined(String)
    case unavailable(String)
    case countered(Double, String)

    var text: String { switch self { case .hired(let t), .declined(let t), .unavailable(let t), .countered(_, let t): return t } }
    var isHired: Bool { if case .hired = self { return true } else { return false } }
    var counterAmount: Double? { if case .countered(let a, _) = self { return a } else { return nil } }
    var tint: Color { switch self { case .hired: return Theme.gain; case .declined, .countered: return Theme.caution; case .unavailable: return Theme.loss } }

    static func counter(_ c: Negotiation.Counter, name: String) -> HireFeedback {
        .countered(c.amount, c.isFinal ? "\(name) says this is as low as they will go." : "\(name) would take the job for this much.")
    }
}

extension HireFeedback {
    var popupRole: PopupRole { isHired ? .effect : .risk }
}
