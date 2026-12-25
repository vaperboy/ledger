import Foundation

enum InboxWords {
    static func headline(waiting: Int) -> String {
        if waiting <= 0 { return "Nothing needs you" }
        return waiting == 1 ? "1 needs your answer" : "\(waiting) need your answer"
    }

    static func line(waiting: Int, dueToday: Int, unread: Int) -> String {
        var parts: [String] = []
        if waiting > 0 && dueToday > 0 { parts.append(waiting == 1 ? "It is due today." : "The first one is due today.") }
        if unread > 0 { parts.append(unread == 1 ? "1 message is new." : "\(unread) messages are new.") }
        return parts.joined(separator: " ")
    }

    static func messages(_ n: Int) -> String { n == 1 ? "1 message" : "\(n) messages" }

    static func filtered(count: Int, filter: InboxFilter, kind: InboxKind?) -> String {
        var words: String = messages(count)
        switch filter {
        case .people: words += " from people"
        case .handled: words = count == 1 ? "1 answered message" : "\(count) answered messages"
        default: break
        }
        if let kind { words += " about " + kind.rawValue.lowercased() } else if filter == .money { words += " about money" }
        return words
    }

    static func filteredLine(company: String?, unread: Int) -> String {
        var parts: [String] = []
        if let company { parts.append("Only from " + company + ".") }
        if unread > 0 { parts.append(unread == 1 ? "1 is new." : "\(unread) are new.") }
        return parts.joined(separator: " ")
    }

    static func now(count: Int, filtering: Bool) -> String {
        "Now: " + (filtering ? "a filtered list" : "everything") + ", " + messages(count) + "."
    }

    static func everyCompany(_ n: Int) -> String { n == 2 ? "Both" : "All" }

    static func due(_ days: Int) -> String { days <= 1 ? "Answer today" : "\(days) days left" }

    static func left(_ days: Int) -> String {
        if days <= 0 { return "Due today" }
        return days == 1 ? "1 day left" : "\(days) days left"
    }

    static func realLeft(_ days: Int) -> String { days == 1 ? "1 real day left" : "\(days) real days left" }

    static func group(_ label: String, count: Int) -> String {
        if label == "Pay requests" { return count == 1 ? "1 person asks for more pay" : "\(count) people ask for more pay" }
        return count == 1 ? "1 message: " + label.lowercased() : "\(count) messages: " + label.lowercased()
    }
}
