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

struct InboxOverview: ScreenSummary {
    var waiting: Int
    var unread: Int
    var deadline: String

    @MainActor
    static func make(_ e: GameEngine) -> InboxOverview {
        let soonest: Int? = e.needsYou.compactMap { (m: Message) -> Int? in m.expiresWeek }.min()
        let unread: Int = e.state.inboxMessages.filter { (m: Message) -> Bool in !m.isRead && !DecisionPopups.countsForBadge(m) }.count
        return InboxOverview(waiting: e.pendingDecisionCount, unread: unread, deadline: deadlineText(soonest, week: e.state.week))
    }

    static func deadlineText(_ expires: Int?, week: Int) -> String {
        guard let expires else { return "None" }
        let left: Int = expires - week
        return left > 0 ? "\(left)w left" : "This week"
    }
}
