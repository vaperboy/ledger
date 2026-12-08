import SwiftUI
import GameCore
import Businesses
import Simulation

enum PhoneApp: String, CaseIterable, Hashable, Identifiable, Codable {
    case bank, atlas
    case market, startups, luxury
    case marketplace, airStay, techPro
    case rankings
    case inbox, desk
    case profile, goals, settings
    case admin
    var id: String { rawValue }

    static let everyday: Set<PhoneApp> = [.bank, .inbox, .profile, .goals, .settings]

    static var launcher: [PhoneApp] { PhoneSection.allCases.flatMap { $0.apps } }

    var title: String {
        switch self {
        case .bank: return "Bank"
        case .atlas: return "Insurance"
        case .market: return "Invest"
        case .startups: return "Startups"
        case .luxury: return "Luxury"
        case .marketplace: return "Marketplace"
        case .airStay: return "AirStay"
        case .techPro: return "TechPro"
        case .rankings: return "Rankings"
        case .inbox: return "Inbox"
        case .desk: return "Notebook"
        case .profile: return "Profile"
        case .goals: return "Goals"
        case .settings: return "Settings"
        case .admin: return "Admin"
        }
    }

    var glyph: String {
        switch self {
        case .bank: return MBGlyph.bank
        case .atlas: return MBGlyph.atlas
        case .market: return MBGlyph.market
        case .startups: return MBGlyph.ventures
        case .luxury: return MBGlyph.luxury
        case .marketplace: return MBGlyph.marketplace
        case .airStay: return MBGlyph.airStay
        case .techPro: return MBGlyph.techPro
        case .rankings: return MBGlyph.rankPodium
        case .inbox: return MBGlyph.inbox
        case .desk: return MBGlyph.deskNotebook
        case .profile: return MBGlyph.person
        case .goals: return MBGlyph.achievements
        case .settings: return MBGlyph.settings
        case .admin: return MBGlyph.adminKey
        }
    }
}

enum PhoneSection: String, CaseIterable, Identifiable {
    case money = "Money"
    case market = "Invest"
    case shops = "Shops"
    case field = "Competition"
    case daily = "Daily"
    case you = "You"
    var id: String { rawValue }

    var apps: [PhoneApp] {
        switch self {
        case .money: return [.bank, .atlas]
        case .market: return [.market, .startups, .luxury]
        case .shops: return [.marketplace, .airStay, .techPro]
        case .field: return [.rankings]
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

    var feature: LevelFeature? {
        switch self {
        case .buy: return .marketplace
        case .auctions: return .auctions
        case .board, .reviews: return .rankings
        case .inbox, .news: return nil
        }
    }

    func visibility(_ e: GameEngine) -> GateVisibility { feature.map { (f: LevelFeature) -> GateVisibility in FeatureUnlocks.visibility(f, e.state) } ?? .open }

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
    var feature: LevelFeature? {
        switch self {
        case .marketplace: return .marketplace
        case .techPro: return .techpro
        case .atlas: return .insurance
        case .luxury: return .luxury
        case .market: return .invest
        case .startups: return .ventures
        case .airStay: return .airStay
        case .rankings: return .rankings
        case .desk: return .desk
        case .goals, .inbox, .settings, .admin, .bank, .profile: return nil
        }
    }

    func visibility(_ e: GameEngine) -> GateVisibility {
        if self == .admin { return AdminAccess.isAdmin ? .open : .hidden }
        if !tabs.isEmpty { return tabs.map { (t: PhoneTab) -> GateVisibility in t.visibility(e) }.reduce(GateVisibility.hidden) { (a: GateVisibility, b: GateVisibility) -> GateVisibility in a.or(b) } }
        return feature.map { (f: LevelFeature) -> GateVisibility in FeatureUnlocks.visibility(f, e.state) } ?? .open
    }

    func isOpen(_ e: GameEngine) -> Bool { visibility(e) == .open }

    var launcherFeature: LevelFeature? {
        ([feature] + tabs.map { (t: PhoneTab) -> LevelFeature? in t.feature }).compactMap { $0 }
            .min { (a: LevelFeature, b: LevelFeature) -> Bool in FeatureUnlocks.unlockLevel(a) < FeatureUnlocks.unlockLevel(b) }
    }

    func launcherState(_ e: GameEngine) -> GateVisibility {
        if self == .admin { return visibility(e) }
        let shown: GateVisibility = visibility(e)
        guard shown == .hidden, let f = launcherFeature else { return shown }
        return FeatureUnlocks.launcherVisibility(f, e.state)
    }
}
