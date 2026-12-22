import Foundation

struct LocalAlert: Equatable, Sendable {
    var id: String
    var category: PushCategory
    var title: String
    var body: String
    var date: Date
    var message: Int?
}

enum PushPlanner {
    struct Waiting: Equatable, Sendable {
        var id: String
        var title: String
        var message: Int?

        init(id: String, title: String, message: Int? = nil) {
            self.id = id
            self.title = title
            self.message = message
        }
    }

    struct Input {
        var now: Date
        var calendar: Calendar
        var reminderHour: Int
        var enabled: Set<PushCategory>
        var sentToday: Int
        var companyName: String
        var serious: Waiting?
        var waiting: [Waiting]
    }

    static let dailyCap: Int = 3
    static let quietFromHour: Int = 22
    static let quietUntilHour: Int = 8
    static let reminderHours: [Int] = [9, 12, 15, 18, 20, 21]
    static let reminderDays: Int = 3
    static let seriousDelay: TimeInterval = 2 * 3600
    static let identifiers: [String] = ["ledger.serious", "ledger.expiry", "ledger.jv.urgent", "ledger.jv.planned", "ledger.goal", "ledger.idle"]
        + (1...reminderDays).map { (day: Int) -> String in "ledger.daily.\(day)" }

    static func outsideQuietHours(_ date: Date, calendar: Calendar) -> Date {
        let hour: Int = calendar.component(.hour, from: date)
        guard hour >= quietFromHour || hour < quietUntilHour else { return date }
        let day: Date = hour >= quietFromHour ? calendar.date(byAdding: .day, value: 1, to: date) ?? date : date
        return calendar.date(bySettingHour: quietUntilHour, minute: 0, second: 0, of: day) ?? date
    }

    static func plan(_ input: Input) -> [LocalAlert] {
        var ranked: [(rank: Int, alert: LocalAlert)] = []
        func add(_ rank: Int, _ id: String, _ category: PushCategory, _ title: String, _ body: String, _ date: Date, _ message: Int? = nil) {
            guard input.enabled.contains(category) else { return }
            let alert = LocalAlert(id: id, category: category, title: title, body: body,
                                   date: outsideQuietHours(date, calendar: input.calendar), message: message)
            ranked.append((rank: rank, alert: alert))
        }
        if let s = input.serious {
            add(0, "ledger.serious", .events, s.title, "A serious decision is waiting for you.", input.now.addingTimeInterval(seriousDelay), s.message)
        }
        for w in input.waiting {
            switch w.id {
            case "ledger.expiry" where input.serious == nil:
                add(1, w.id, .events, w.title, "A decision is about to expire.", input.now.addingTimeInterval(20 * 3600), w.message)
            case "ledger.jv.urgent":
                add(0, w.id, .board, w.title, "An emergency board meeting waits for your vote.", input.now.addingTimeInterval(3 * 3600))
            case "ledger.jv.planned":
                add(1, w.id, .board, w.title, "A board meeting waits for your vote.", input.now.addingTimeInterval(20 * 3600))
            default:
                break
            }
        }
        for day in 1...reminderDays {
            guard let other = input.calendar.date(byAdding: .day, value: day, to: input.now),
                  let at = input.calendar.date(bySettingHour: input.reminderHour, minute: 0, second: 0, of: other) else { continue }
            add(2, "ledger.daily.\(day)", .daily, input.companyName, "Your company is waiting for its next day.", at)
        }
        let byDay = Dictionary(grouping: ranked) { input.calendar.startOfDay(for: $0.alert.date) }
        var out: [LocalAlert] = []
        for (day, items) in byDay {
            let used: Int = day == input.calendar.startOfDay(for: input.now) ? input.sentToday : 0
            let ordered = items.sorted { $0.rank != $1.rank ? $0.rank < $1.rank : $0.alert.date < $1.alert.date }
            let urgent = ordered.filter { $0.rank == 0 }
            let others = ordered.filter { $0.rank != 0 }
            out += (urgent + others.prefix(max(0, dailyCap - used - urgent.count))).map(\.alert)
        }
        return out.sorted { $0.date != $1.date ? $0.date < $1.date : $0.id < $1.id }
    }
}

enum PushRoute: Equatable {
    case message(Int)
    case inbox, buy, auctions, shares, suppliers, franchise, friends, rankings, home

    static func from(category: String?, message: Int?) -> PushRoute {
        if category == "summary" { return .inbox }
        guard let c = category.flatMap(PushCategory.init(rawValue:)) else { return .home }
        switch c {
        case .events: return message.map(PushRoute.message) ?? .inbox
        case .daily: return .home
        case .board: return .inbox
        case .sale, .bid, .contracts: return .buy
        case .auction: return .auctions
        case .shares: return .shares
        case .supplier, .delivery: return .suppliers
        case .franchise: return .franchise
        case .gift, .friends, .messages, .race: return .friends
        case .rank: return .rankings
        }
    }
}
