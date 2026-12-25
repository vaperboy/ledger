import Foundation
import Businesses
import Simulation

enum SupplyWords {
    static func when(_ days: Int) -> String {
        switch days {
        case ...0: return "today"
        case 1: return "tomorrow"
        default: return "in \(days) days"
        }
    }

    static func headline(_ outlook: SupplyOutlook) -> String {
        let short: [SupplyLine] = outlook.short
        if let first = outlook.runsOutInDays {
            return short.count == 1 ? "\(short[0].name): runs out \(when(first))." : "\(short.count) run out \(when(first))."
        }
        return outlook.byHand ? "Nothing to order yet." : "Your manager orders the goods."
    }

    static func detail(_ outlook: SupplyOutlook) -> String {
        if let last = outlook.lastOrderInDays { return lastDay(last) }
        if let first = outlook.lines.first { return "\(first.name): \(left(first.runsOutInDays)) left." }
        return "This business buys no goods."
    }

    static func lastDay(_ days: Int) -> String {
        if days < 0 { return "Too late to get it in time. Order now." }
        if days == 0 { return "Last day to order: today." }
        return "Last day to order: \(when(days))."
    }

    static func left(_ days: Int) -> String { days == 1 ? "1 day" : "\(days) days" }

    static func arrives(_ days: Int) -> String { "arrives \(when(days))" }

    static func button(_ outlook: SupplyOutlook) -> String {
        let short: [SupplyLine] = outlook.short
        switch short.count {
        case 1: return "Order 1 week of \(short[0].name.lowercased())"
        case 2: return "Order 1 week of both"
        case 3: return "Order 1 week of all three"
        default: return "Order 1 week of all \(short.count)"
        }
    }

    static func ordered(_ result: SupplyOrderResult) -> String {
        guard result.orders > 0 else { return result.refusal ?? "Nothing was ordered." }
        return "Ordered. It \(arrives(result.arrivesInDays))."
    }

    static func late(_ history: [SupplierWeekRecord]) -> Int { history.suffix(4).filter { !$0.onTime }.count }

    static func record(_ history: [SupplierWeekRecord]) -> String {
        if history.isEmpty { return "New to you" }
        let late: Int = history.filter { !$0.onTime }.count
        return late == 0 ? "Always on time" : "Late \(late) of \(history.count)"
    }

    static func versus(_ price: Double, average: Double?, money: (Double) -> String) -> String? {
        guard let average, average > 0 else { return nil }
        let gap: Double = price - average
        if abs(gap) < average * 0.01 { return "about average" }
        return money(abs(gap)) + (gap < 0 ? " below average" : " above average")
    }

    static func standing(current: Double?, others: [Double]) -> (title: String, detail: String) {
        guard let current else { return ("Pick a seller.", "Nobody brings this yet.") }
        let less: Int = others.filter { $0 < current - 0.005 }.count
        if less == 0 { return ("You have the cheapest seller.", "Nobody asks less.") }
        let asks: String = less == 1 ? "One seller asks less." : "\(less) sellers ask less."
        if others.allSatisfy({ $0 <= current + 0.005 }) { return ("You pay the most.", asks) }
        return (asks, "You could pay less.")
    }
}
