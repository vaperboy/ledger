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
    /// Shown only to administrator accounts.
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
        case .bank: return Glyph.bank
        case .stats: return Glyph.stats
        case .atlas: return Glyph.atlas
        case .market: return Glyph.market
        case .luxury: return Glyph.luxury
        case .marketplace: return Glyph.marketplace
        case .airStay: return Glyph.airStay
        case .techPro: return Glyph.techPro
        case .store: return Glyph.shopBag
        case .auctions: return Glyph.auctionGavel
        case .competition: return Glyph.rivalsFlag
        case .rankings: return Glyph.rankPodium
        case .world: return Glyph.civicDome
        case .inbox: return Glyph.inbox
        case .news: return Glyph.news
        case .desk: return Glyph.deskNotebook
        case .profile: return Glyph.person
        case .season: return Glyph.achievements
        case .settings: return Glyph.settings
        case .admin: return Glyph.adminKey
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

extension Glyph {
    static let shopBag = "M5 8 H19 L18 20 H6 Z M9 8 V6 A3 3 0 0 1 15 6 V8 M9 12 V13 M15 12 V13"
    static let auctionGavel = "M10 4 L16 10 L13 13 L7 7 Z M11 12 L4 19 M13 20 H21"
    static let rankPodium = "M3 20 H21 M4 20 V13 H9 V20 M9 20 V7 H15 V20 M15 20 V15 H20 V20"
    static let rivalsFlag = "M7 4 V20 M7 5 H18 L15 8.5 L18 12 H7"
    static let adminKey = "M12 3 L19 6 V11 C19 15.5 16 19 12 21 C8 19 5 15.5 5 11 V6 Z M12 9 V13 M12 16 V16.5"
}

extension PhoneApp {
    var tint: Color {
        switch self {
        case .bank: return Color(hex: 0x86B4A0)
        case .stats: return Color(hex: 0x7F9CC0)
        case .atlas: return Color(hex: 0x7F9FC8)
        case .market: return Color(hex: 0x86B890)
        case .luxury: return Color(hex: 0xC48CB8)
        case .marketplace: return Color(hex: 0x4FA39B)
        case .airStay: return Color(hex: 0xCF6A6A)
        case .techPro: return Color(hex: 0x7FB088)
        case .store: return Color(hex: 0xE0BC5E)
        case .auctions: return Color(hex: 0xC9A66B)
        case .competition: return Color(hex: 0xB78F8A)
        case .rankings: return Color(hex: 0xD2B97C)
        case .world: return Color(hex: 0xCBAA6B)
        case .inbox: return Color(hex: 0xCF9A6A)
        case .news: return Color(hex: 0x7F9BC4)
        case .desk: return Color(hex: 0xB9A27A)
        case .profile: return Color(hex: 0xD6B889)
        case .season: return Color(hex: 0xD6B889)
        case .settings: return Color(hex: 0xA19B8F)
        case .admin: return Color(hex: 0xC97B5A)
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

    /// Apps that open with a level feature of their own rather than a gate.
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

/// The one table that paces the launcher for apps with no level feature of their own. Bank, Goals, Inbox, Stats, Settings and Store are
/// always open. An app opens at its level or once the player owns enough companies; saves without the ladder see everything.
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
    /// What the launcher shows: far-off apps appear dimmed with their unlock line rather than vanishing, and an app with something waiting is always open.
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
