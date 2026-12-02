import SwiftUI
import GameCore
import Businesses
import Simulation

enum PhoneApp: String, CaseIterable, Hashable, Identifiable, Codable {
    case bank, stats, atlas
    case market, luxury
    case marketplace, auctions, airStay, techPro, store
    case competition, rankings, world
    case inbox, news, desk
    case profile, season, settings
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
        case .store: return "Store"
        case .auctions: return "Auctions"
        case .competition: return "Reviews"
        case .rankings: return "Rankings"
        case .world: return "World"
        case .inbox: return "Inbox"
        case .news: return "News"
        case .desk: return "Desk"
        case .profile: return "Profile"
        case .season: return "Goals"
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
        case .store: return MBGlyph.shopBag
        case .auctions: return MBGlyph.auctionGavel
        case .competition: return MBGlyph.rivalsFlag
        case .rankings: return MBGlyph.rankPodium
        case .world: return MBGlyph.civicDome
        case .inbox: return MBGlyph.inbox
        case .news: return MBGlyph.news
        case .desk: return MBGlyph.deskNotebook
        case .profile: return MBGlyph.person
        case .season: return MBGlyph.achievements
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
        case .marketplace: return "Used items from private sellers"
        case .airStay: return "Offices, shops and storage to rent"
        case .techPro: return "Software, hardware, tools and vehicles"
        case .store: return "Gold, boxes and cosmetics"
        case .auctions: return "Bid on artifacts and cards, or sell your own"
        case .competition: return "What customers say about your companies"
        case .rankings: return "Leaderboards and the Hall of Fame"
        case .world: return "One president, one treasury, every country"
        case .inbox: return "Decisions, offers and warnings"
        case .news: return "The world, other players, government and weather"
        case .desk: return "One small question a day, and your notebook"
        case .profile: return "You, your trophies and your friends"
        case .season: return "Daily, weekly, season and long-term goals"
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
        case .shops: return [.marketplace, .auctions, .airStay, .techPro]
        case .field: return [.competition, .rankings, .world]
        case .daily: return [.inbox, .news, .desk]
        case .you: return [.profile, .season, .settings, .admin]
        }
    }
}

extension GateVisibility {
    var lockText: String? {
        if case .locked(let text) = self { return text }
        return nil
    }
}

extension PhoneApp {
    var gate: Gate? {
        switch self {
        case .inbox, .stats, .settings, .desk, .store, .profile, .market, .rankings, .competition, .auctions, .bank, .news, .season: return nil
        case .marketplace: return .marketplace
        case .airStay: return .airstay
        case .techPro: return .techpro
        case .atlas: return .insurance
        case .luxury: return .luxury
        case .world, .admin: return nil
        }
    }

    var levelFeature: LevelFeature? {
        switch self {
        case .auctions: return .auctions
        case .world: return .government
        case .desk: return .desk
        default: return nil
        }
    }

    func visibility(_ e: GameEngine) -> GateVisibility {
        if self == .admin { return AdminAccess.isAdmin ? .open : .hidden }
        if let rule = PhoneUnlocks.rule(self), !rule.isOpen(e.state) { return .locked(rule.line) }
        if let f = levelFeature { return LevelGates.visibility(f, e.state) }
        if self == .competition { return Gates.visibility(.reviews, e.state, data: e.data) }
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
        .news: Rule(level: 3, companies: 2),
        .market: Rule(level: 4, companies: 2),
        .rankings: Rule(level: 6, companies: 3),
    ]

    static func rule(_ app: PhoneApp) -> Rule? { table[app] }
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
