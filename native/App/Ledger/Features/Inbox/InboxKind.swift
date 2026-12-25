import GameCore
import Simulation
import Businesses
import Events

enum InboxKind: String, CaseIterable, Hashable, Sendable, Identifiable {
    case money = "Money"
    case team = "Team"
    case property = "Property"
    case rivals = "Rivals"
    case customers = "Customers"
    case reports = "Reports"
    case updates = "Updates"

    var id: String { rawValue }

    static func of(_ m: Message) -> InboxKind {
        if m.doc != nil { return .reports }
        switch InboxRowSummary.category(m) {
        case .bank: return .money
        case .team: return .team
        case .home: return .property
        case .chartUp: return .rivals
        case .person: return .customers
        default: return .updates
        }
    }
}

