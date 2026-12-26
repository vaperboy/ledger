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
        if let missing = outlook.lines.first(where: { $0.sellerName == nil }) { return "\(missing.name): no supplier yet." }
        return outlook.byHand ? "Nothing to order yet." : "Everything arrives by itself."
    }

    static func fine(_ names: [String]) -> String {
        let shown: [String] = names.enumerated().map { (n: Int, name: String) -> String in n == 0 ? name : name.prefix(1).lowercased() + name.dropFirst() }
        switch shown.count {
        case 1: return "\(shown[0]) is fine."
        case 2: return "\(shown[0]) and \(shown[1]) are fine."
        default: return "\(shown.count) others are fine."
        }
    }

    static func stock(_ days: Int, short: Bool) -> (top: String, bottom: String) {
        guard short || days <= 0 else { return (left(days), "left") }
        let top: String = when(days)
        return (top.prefix(1).uppercased() + top.dropFirst(), "runs out")
    }

    static func detail(_ outlook: SupplyOutlook) -> String {
        let fineNames: [String] = outlook.lines.filter { !$0.isShort && $0.sellerName != nil }.map(\.name)
        if !outlook.short.isEmpty && !fineNames.isEmpty { return fine(fineNames) }
        if let last = outlook.lastOrderInDays { return lastDay(last) }
        if let first = outlook.lines.first { return outlook.byHand ? "\(first.name) is the first to run out, \(when(first.runsOutInDays))." : "Your manager orders the goods." }
        return "This business buys no goods."
    }

    static func lastDay(_ days: Int) -> String {
        if days < 0 { return "Too late to get it in time. Order now." }
        if days == 0 { return "Last day to order: today." }
        return "Last day to order: \(when(days))."
    }

    static func left(_ days: Int) -> String { days == 1 ? "1 day" : "\(days) days" }

    static func arrives(_ days: Int) -> String { "arrives \(when(days))" }

    static func arrival(lead: Int, runsOut: Int) -> String {
        let comes: String = "Arrives \(when(lead))."
        guard lead > runsOut else { return comes }
        return comes + " You will be short for \(left(lead - runsOut))."
    }

    static func button(_ outlook: SupplyOutlook) -> String {
        let short: [SupplyLine] = outlook.short
        switch short.count {
        case 1: return "Order \(short[0].name.lowercased())"
        case 2: return "Order both"
        case 3: return "Order all three"
        default: return "Order all \(short.count)"
        }
    }

    static func ordered(_ result: SupplyOrderResult) -> String {
        guard result.orders > 0 else { return result.refusal ?? "Nothing was ordered." }
        return "Ordered. It \(arrives(result.arrivesInDays))."
    }

    static func record(_ history: [SupplierWeekRecord]) -> String {
        if history.isEmpty { return "New to you" }
        let late: Int = history.filter { !$0.onTime }.count
        return late == 0 ? "Always on time" : "Late \(late) of \(history.count)"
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
