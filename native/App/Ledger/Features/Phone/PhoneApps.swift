import SwiftUI
import GameCore
import Businesses
import Simulation

enum PhoneApp: String, CaseIterable, Hashable, Identifiable, Codable {
    case bank, stats, atlas
    case market, luxury
    case marketplace, airStay, techPro
    case rankings, world
    case inbox, desk
    case profile, goals, settings
    case admin
    var id: String { rawValue }

    static var launcher: [PhoneApp] { PhoneSection.allCases.flatMap { $0.apps } }

    var title: String {
        switch self {
        case .bank: return "Bank"
        case .stats: return "Stats"
        case .atlas: return "Insurance"
        case .market: return "Market"
        case .luxury: return "Luxury"
        case .marketplace: return "Marketplace"
        case .airStay: return "AirStay"
        case .techPro: return "TechPro"
        case .rankings: return "Rankings"
        case .world: return "World"
        case .inbox: return "Inbox"
        case .desk: return "Desk"
        case .profile: return "Profile"
        case .goals: return "Goals"
        case .settings: return "Settings"
        case .admin: return "Admin"
        }
    }

    var glyph: String {
        switch self {
        case .bank: return MBGlyph.bank
        case .stats: return MBGlyph.stats
        case .atlas: return MBGlyph.atlas
        case .market: return MBGlyph.market
        case .luxury: return MBGlyph.luxury
        case .marketplace: return MBGlyph.marketplace
        case .airStay: return MBGlyph.airStay
        case .techPro: return MBGlyph.techPro
        case .rankings: return MBGlyph.rankPodium
        case .world: return MBGlyph.civicDome
        case .inbox: return MBGlyph.inbox
        case .desk: return MBGlyph.deskNotebook
        case .profile: return MBGlyph.person
        case .goals: return MBGlyph.achievements
        case .settings: return MBGlyph.settings
        case .admin: return MBGlyph.adminKey
        }
    }

    var subtitle: String {
        switch self {
        case .bank: return "Cash, accounts, savings and loans"
        case .stats: return "You, your companies, your money and your records"
        case .atlas: return "Cover for your companies"
        case .market: return "Your markets, companies, investments and the exchange"
        case .luxury: return "Cars, watches, art, yachts, jets and homes"
        case .marketplace: return "Used items from private sellers, and auctions"
        case .airStay: return "Offices, shops and storage to rent"
        case .techPro: return "Software, hardware, tools and vehicles"
        case .rankings: return "Leaderboards, the Hall of Fame and customer reviews"
        case .world: return "One president, one treasury, every country"
        case .inbox: return "Decisions, offers, warnings and the news"
        case .desk: return "One small question a day, and your notebook"
        case .profile: return "You, your trophies and your friends"
        case .goals: return "Daily, weekly, season and long-term goals"
        case .settings: return "How much you decide, saving, haptics"
        case .admin: return "Prices, limits, gift codes, grants, events and the log"
        }
    }
}

enum PhoneSection: String, CaseIterable, Identifiable {
    case money = "Money"
    case market = "Market"
    case shops = "Shops"
    case field = "Competition and World"
    case daily = "Daily"
    case you = "You"
    var id: String { rawValue }

    var apps: [PhoneApp] {
        switch self {
        case .money: return [.bank, .stats, .atlas]
        case .market: return [.market, .luxury]
        case .shops: return [.marketplace, .airStay, .techPro]
        case .field: return [.rankings, .world]
        case .daily: return [.inbox, .desk]
        case .you: return [.profile, .goals, .settings, .admin]
        }
    }
}

enum PhoneTab: String, CaseIterable, Hashable, Identifiable {
    case buy, auctions
    case board, reviews
    case inbox, news
    var id: String { rawValue }

    var app: PhoneApp {
        switch self {
        case .buy, .auctions: return .marketplace
        case .board, .reviews: return .rankings
        case .inbox, .news: return .inbox
        }
    }

    var title: String {
        switch self {
        case .buy: return "Buy"
        case .auctions: return "Auctions"
        case .board: return "Board"
        case .reviews: return "Reviews"
        case .inbox: return "Inbox"
        case .news: return "News"
        }
    }

    var visitKey: String? {
        switch self {
        case .news: return "news"
        case .reviews: return "competition"
        default: return nil
        }
    }

    func visibility(_ e: GameEngine) -> GateVisibility {
        switch self {
        case .buy: return Gates.visibility(.marketplace, e.state, data: e.data)
        case .auctions: return LevelGates.visibility(.auctions, e.state)
        case .reviews: return Gates.visibility(.reviews, e.state, data: e.data)
        case .board, .news:
            if let rule = PhoneUnlocks.rule(self), !rule.isOpen(e.state) { return .locked(rule.line) }
            return .open
        case .inbox: return .open
        }
    }

    static func requested(by request: AppRequest) -> PhoneTab? {
        switch request {
        case .message: return .inbox
        case .newsPlayers: return .news
        case .auctionListing: return .auctions
        default: return nil
        }
    }
}

struct PhoneLink: Equatable {
    var app: PhoneApp
    var tab: PhoneTab?

    init(app: PhoneApp, tab: PhoneTab? = nil) {
        self.app = app
        self.tab = tab
    }

    init?(key: String) {
        switch key {
        case "news": self.init(app: .inbox, tab: .news)
        case "competition": self.init(app: .rankings, tab: .reviews)
        case "auctions": self.init(app: .marketplace, tab: .auctions)
        case "season": self.init(app: .goals)
        default:
            guard let app = PhoneApp(rawValue: key) else { return nil }
            self.init(app: app)
        }
    }

    var title: String { tab?.title ?? app.title }
    var route: NavRoute { tab.map { NavRoute.appTab($0) } ?? NavRoute.app(app) }
}

extension PhoneApp {
    var tabs: [PhoneTab] { PhoneTab.allCases.filter { (t: PhoneTab) -> Bool in t.app == self } }
}

extension GateVisibility {
    var lockText: String? {
        if case .locked(let text) = self { return text }
        return nil
    }

    fileprivate var rank: Int {
        switch self {
        case .open: return 2
        case .locked: return 1
        case .hidden: return 0
        }
    }

    fileprivate func or(_ other: GateVisibility) -> GateVisibility { other.rank > rank ? other : self }
}

extension PhoneApp {
    var gate: Gate? {
        switch self {
        case .marketplace: return .marketplace
        case .airStay: return .airstay
        case .techPro: return .techpro
        case .atlas: return .insurance
        case .luxury: return .luxury
        case .inbox, .stats, .settings, .desk, .profile, .market, .rankings, .bank, .goals, .world, .admin: return nil
        }
    }

    var levelFeature: LevelFeature? {
        switch self {
        case .world: return .government
        case .desk: return .desk
        default: return nil
        }
    }

    func visibility(_ e: GameEngine) -> GateVisibility {
        if self == .admin { return AdminAccess.isAdmin ? .open : .hidden }
        if !tabs.isEmpty { return tabs.map { (t: PhoneTab) -> GateVisibility in t.visibility(e) }.reduce(GateVisibility.hidden) { (a: GateVisibility, b: GateVisibility) -> GateVisibility in a.or(b) } }
        if let rule = PhoneUnlocks.rule(self), !rule.isOpen(e.state) { return .locked(rule.line) }
        if let f = levelFeature { return LevelGates.visibility(f, e.state) }
        guard let gate else { return .open }
        return Gates.visibility(gate, e.state, data: e.data)
    }
}

enum PhoneUnlocks {
    struct Rule {
        var level: Int
        var companies: Int

        var line: String { "Unlocks at level \(level)" }

        func isOpen(_ s: GameState) -> Bool {
            guard Gates.ladderOn(s), !FeatureUnlocks.allOpen(s) else { return true }
            return LevelCurve.level(s) >= level || Gates.companiesOwned(s) >= companies
        }
    }

    static let table: [PhoneApp: Rule] = [
        .profile: Rule(level: 2, companies: 2),
        .market: Rule(level: 4, companies: 2),
    ]

    static let tabTable: [PhoneTab: Rule] = [
        .news: Rule(level: 3, companies: 2),
        .board: Rule(level: 6, companies: 3),
    ]

    static func rule(_ app: PhoneApp) -> Rule? { table[app] }
    static func rule(_ tab: PhoneTab) -> Rule? { tabTable[tab] }
}

extension PhoneApp {
    func launcherState(_ e: GameEngine, waiting: Bool) -> GateVisibility {
        let v: GateVisibility = visibility(e)
        if self == .admin { return v }
        if waiting { return .open }
        guard v == .hidden else { return v }
        if let f = levelFeature { return .locked(LevelGates.lockLine(f)) }
        if let line = gate?.lockText { return .locked(line) }
        return .open
    }
}
