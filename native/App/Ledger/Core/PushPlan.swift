import Foundation

struct LocalAlert: Equatable, Sendable {
    var id: String
    var category: PushCategory
    var title: String
    var body: String
    var date: Date
    var message: Int?
    var page: String? = nil
    var keys: [String] = []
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

    struct News: Equatable, Sendable {
        var category: PushCategory
        var page: String
        var keys: [String]
        var title: String
        var body: String
        var urgent: Bool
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
        var news: [News] = []
        var delivered: Set<String> = []
        var facts: [String] = []
        var streakDays: Int = 0
    }

    static let dailyCap: Int = 3
    static let quietFromHour: Int = 22
    static let quietUntilHour: Int = 8
    static let reminderHours: [Int] = [9, 12, 15, 18, 20, 21]
    static let reminderDays: Int = 3
    static let streakDay: Int = 6
    static let seriousDelay: TimeInterval = 2 * 3600
    static let urgentNewsDelay: TimeInterval = 2 * 3600
    static let newsDelay: TimeInterval = 4 * 3600
    static let newsSlots: Int = 6
    static let newsDaysAhead: Int = 3
    static let identifiers: [String] = ["ledger.serious", "ledger.expiry", "ledger.jv.urgent", "ledger.jv.planned", "ledger.goal", "ledger.idle"]
        + (1...reminderDays).map { (day: Int) -> String in "ledger.daily.\(day)" }
        + ["ledger.streak"]
        + (1...newsSlots).map { (slot: Int) -> String in "ledger.news.\(slot)" }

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
                add(1, w.id, .events, w.title, "A decision is waiting for you.", input.now.addingTimeInterval(20 * 3600), w.message)
            case "ledger.jv.urgent":
                add(0, w.id, .board, w.title, "An emergency board meeting waits for your vote.", input.now.addingTimeInterval(3 * 3600))
            case "ledger.jv.planned":
                add(1, w.id, .board, w.title, "A board meeting waits for your vote.", input.now.addingTimeInterval(20 * 3600))
            default:
                break
            }
        }
        func reminderTime(_ day: Int) -> Date? {
            input.calendar.date(byAdding: .day, value: day, to: input.now).flatMap { input.calendar.date(bySettingHour: input.reminderHour, minute: 0, second: 0, of: $0) }
        }
        for day in 1...reminderDays {
            guard let at = reminderTime(day) else { continue }
            let body: String = input.facts.isEmpty ? "Your company is waiting for its next day." : input.facts[(day - 1) % input.facts.count]
            add(2, "ledger.daily.\(day)", .daily, input.companyName, body, at)
        }
        if input.streakDays > 0, let at = reminderTime(streakDay) {
            add(2, "ledger.streak", .daily, input.companyName, "Your \(input.streakDays)-day streak is still safe if you open today or tomorrow.", at)
        }
        var taken: [Date: Int] = [:]
        let today: Date = input.calendar.startOfDay(for: input.now)
        for item in ranked where item.rank < 2 { taken[input.calendar.startOfDay(for: item.alert.date), default: 0] += 1 }
        let fresh: [News] = input.news.filter { (n: News) -> Bool in input.enabled.contains(n.category) && !Set(n.keys).isSubset(of: input.delivered) }
        for (slot, n) in fresh.prefix(newsSlots).enumerated() {
            var date: Date = outsideQuietHours(input.now.addingTimeInterval(n.urgent ? urgentNewsDelay : newsDelay), calendar: input.calendar)
            var moved: Int = 0
            func full(_ date: Date) -> Bool {
                let day: Date = input.calendar.startOfDay(for: date)
                return taken[day, default: 0] + (day == today ? input.sentToday : 0) >= dailyCap
            }
            while full(date) && moved < newsDaysAhead {
                guard let next = input.calendar.date(byAdding: .day, value: 1, to: date),
                      let at = input.calendar.date(bySettingHour: input.reminderHour, minute: 0, second: 0, of: next) else { break }
                date = outsideQuietHours(at, calendar: input.calendar)
                moved += 1
            }
            guard !full(date) else { continue }
            taken[input.calendar.startOfDay(for: date), default: 0] += 1
            ranked.append((rank: 1, alert: LocalAlert(id: "ledger.news.\(slot + 1)", category: n.category, title: n.title, body: n.body,
                                                      date: date, page: n.page, keys: n.keys)))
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
    case inbox, buy, auctions, shares, suppliers, franchise, friends, race, rankings, home
    case tax, trouble, insurance, map, goals, pass, homes, myListings, offers, groupGoals

    static let pages: [String: PushRoute] = [
        "tax": .tax, "trouble": .trouble, "insurance": .insurance, "map": .map, "city": .map, "goals": .goals, "pass": .pass,
        "homes": .homes, "marketplace": .buy, "mylistings": .myListings, "offers": .offers, "rankings": .rankings, "group": .groupGoals, "inbox": .inbox,
    ]

    static func from(category: String?, message: Int?, page: String? = nil) -> PushRoute {
        if category == "summary" { return .inbox }
        if let page, let route = pages[page] { return route }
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
        case .gift, .friends, .messages: return .friends
        case .race: return .race
        case .rank: return .rankings
        case .money: return .tax
        case .property: return .homes
        case .rewards: return .goals
        case .city: return .map
        }
    }
}
