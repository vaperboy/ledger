import Foundation

struct AdminToday: Decodable, Equatable, Sendable {
    var trades: Int
}

struct AdminOverviewSummary: Equatable {
    var maintenance: Bool?
    var minBuild: Int?
    var waitingChanges: Int
    var computers: String
    var crashReports: Int
    var openGiftCodes: Int
    var eventNow: String

    var status: String {
        guard let maintenance else { return "Not loaded" }
        return maintenance ? "Maintenance on" : "Open to players"
    }

    static func make(launch: LaunchConfig?, waiting: Int, computers: AdminComputerPlayers?, crashes: [CrashBuild], gifts: [AdminGift], events: AdminEvents?) -> AdminOverviewSummary {
        AdminOverviewSummary(
            maintenance: launch?.maintenance,
            minBuild: launch?.minBuild,
            waitingChanges: waiting,
            computers: computers.map { (c: AdminComputerPlayers) -> String in "\(c.count - c.paused) of \(c.count)" } ?? "\u{2013}",
            crashReports: crashes.reduce(0) { (sum: Int, b: CrashBuild) -> Int in sum + b.count },
            openGiftCodes: gifts.filter { (g: AdminGift) -> Bool in !g.expired && g.redeemed < g.uses }.count,
            eventNow: events.map { (e: AdminEvents) -> String in e.title(e.current) } ?? "\u{2013}")
    }
}

enum AdminGroup: String, CaseIterable, Identifiable {
    case city = "City"
    case players = "Players"
    case store = "Store"
    case world = "World"
    case system = "Launch and system"

    var id: String { rawValue }

    var sections: [AdminApp.Section] {
        switch self {
        case .city: return [.city, .town, .map, .tax]
        case .players: return [.reports, .usage, .grant, .feedback]
        case .store: return [.prices, .limits, .gifts, .events]
        case .world: return [.world, .roads, .computers, .rules, .queue]
        case .system: return [.launch, .tools, .log]
        }
    }
}
