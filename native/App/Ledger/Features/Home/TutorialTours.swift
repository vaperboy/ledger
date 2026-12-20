import SwiftUI
import Businesses
import Simulation

enum FirstRunFlags {
    static func appHelp(_ appID: String) -> String { "firstRun.appHelp." + appID }
    static func tourFlag(_ id: String) -> String { "firstRun.tour." + id }

    static func seen(_ key: String) -> Bool { UserDefaults.standard.bool(forKey: key) }
    static func mark(_ key: String) { UserDefaults.standard.set(true, forKey: key) }
}

enum CoachStop: Hashable {
    case nextDay, homeCompany, dayResult
    case startBusiness, tradeList, foundContinue, foundReview, foundPay
    case supplierList
    case firstItemRow, itemPrice
    case manageEquipment, manageSuppliers, teamHire
    case tabBar, customTab, tabItem(String)
    case groupCard
    case companyTabs
    case appHeader
    case back
}

struct CoachAnchorKey: PreferenceKey {
    static let defaultValue: [CoachStop: Anchor<CGRect>] = [:]
    static func reduce(value: inout [CoachStop: Anchor<CGRect>], nextValue: () -> [CoachStop: Anchor<CGRect>]) {
        value.merge(nextValue()) { (_: Anchor<CGRect>, new: Anchor<CGRect>) -> Anchor<CGRect> in new }
    }
}

extension View {
    func coachAnchor(_ stop: CoachStop, enabled: Bool = true) -> some View {
        transformAnchorPreference(key: CoachAnchorKey.self, value: .bounds) { (value: inout [CoachStop: Anchor<CGRect>], a: Anchor<CGRect>) in
            if enabled { value[stop] = a }
        }
    }
}

struct CoachMark: Equatable {
    var stop: CoachStop
    var text: String
    var fallback: CoachStop? = nil

    func anchor(in anchors: [CoachStop: Anchor<CGRect>]) -> Anchor<CGRect>? {
        if let a = anchors[stop] { return a }
        if let f = fallback { return anchors[f] }
        return nil
    }
}

enum CoachTrigger: Equatable {
    case tab(AppTab)
    case app(PhoneApp)
    case anywhere
}

struct CoachTour {
    var id: String
    var feature: LevelFeature
    var trigger: CoachTrigger
    var marks: [CoachMark]
    var delay: Double = 0.6

    var key: String { FirstRunFlags.tourFlag(id) }
}

@MainActor
enum CoachPacing {
    static let gap: TimeInterval = 60
    private static var last: Date?

    static var allows: Bool {
        guard let last, !TestHooks.shared.coachUnpaced else { return true }
        return Date().timeIntervalSince(last) >= gap
    }

    static func record() { last = Date() }
}

enum CoachTours {
    static func tutorial(_ step: TutorialStep) -> [CoachMark] {
        let home: CoachStop = .tabItem(AppTab.company.rawValue)
        switch step {
        case .chooseTrade:
            return [
                CoachMark(stop: .foundContinue, text: "Tap Continue to set up this company."),
                CoachMark(stop: .tradeList, text: "Pick a trade. Payback is how long it takes to earn the start-up cost back."),
                CoachMark(stop: .startBusiness, text: "Tap Start a business to pick your first trade."),
                CoachMark(stop: home, text: "Go Home to start your first business."),
                CoachMark(stop: .back, text: "Go back Home to start your first business."),
            ]
        case .setUpCompany:
            return [
                CoachMark(stop: .foundReview, text: "Choose a name, how you sell and your place, then tap Review."),
                CoachMark(stop: .foundContinue, text: "Tap Continue to set up this company."),
                CoachMark(stop: .tradeList, text: "Pick a trade to set up."),
                CoachMark(stop: .startBusiness, text: "Tap Start a business to pick your first trade."),
                CoachMark(stop: home, text: "Go Home to start your first business."),
            ]
        case .signCompany:
            return [
                CoachMark(stop: .foundPay, text: "Check the total, then tap Found to open your company."),
                CoachMark(stop: .foundReview, text: "Tap Review to check the total."),
                CoachMark(stop: .foundContinue, text: "Tap Continue to set up this company."),
                CoachMark(stop: .startBusiness, text: "Tap Start a business to pick your first trade."),
                CoachMark(stop: home, text: "Go Home to start your first business."),
            ]
        case .setPrice:
            return [
                CoachMark(stop: .itemPrice, text: "Set your price, then save."),
                CoachMark(stop: .firstItemRow, text: "Tap your product to price it."),
                CoachMark(stop: .companyTabs, text: "Tap Sales to find your product."),
                CoachMark(stop: .homeCompany, text: "Open your company to set a price."),
                CoachMark(stop: home, text: "Go Home, then open your company."),
                CoachMark(stop: .back, text: "Go back, then open your company."),
            ]
        case .hire:
            return [
                CoachMark(stop: .teamHire, text: "Tap Hire to see who wants to work for you."),
                CoachMark(stop: .companyTabs, text: "Tap Team to hire staff."),
                CoachMark(stop: .homeCompany, text: "Open your company to hire staff."),
                CoachMark(stop: home, text: "Go Home, then open your company."),
                CoachMark(stop: .back, text: "Go back, then open your company."),
            ]
        case .equipment:
            return [
                CoachMark(stop: .manageEquipment, text: "Tap Equipment to check your machines."),
                CoachMark(stop: .companyTabs, text: "Tap Manage to find your equipment."),
                CoachMark(stop: .homeCompany, text: "Open your company to check its equipment."),
                CoachMark(stop: home, text: "Go Home, then open your company."),
                CoachMark(stop: .back, text: "Go back, then open your company."),
            ]
        case .suppliers:
            return [
                CoachMark(stop: .supplierList, text: "Suppliers sell you stock online. Each need has one supplier on a rolling contract, and buying together earns a group discount. Tap a need to compare suppliers."),
                CoachMark(stop: .manageSuppliers, text: "Tap Suppliers to see who sells you stock online."),
                CoachMark(stop: .companyTabs, text: "Tap Manage to find your suppliers."),
                CoachMark(stop: .homeCompany, text: "Open your company to see its suppliers."),
                CoachMark(stop: home, text: "Go Home, then open your company."),
                CoachMark(stop: .back, text: "Go back, then open your company."),
            ]
        case .nextDay:
            return [
                CoachMark(stop: .nextDay, text: "Play the day: tap Next day."),
                CoachMark(stop: home, text: "Go Home to play the day."),
                CoachMark(stop: .back, text: "Go back Home to play the day."),
            ]
        case .readResult:
            return [
                CoachMark(stop: .dayResult, text: "Your day: customers served and cash made."),
                CoachMark(stop: home, text: "Go Home to see how your day went."),
                CoachMark(stop: .back, text: "Go back Home to see how your day went."),
            ]
        }
    }

    private static let destinations: [(feature: LevelFeature, trigger: CoachTrigger, stop: CoachStop, fallback: CoachStop?)] = [
        (.phone, .tab(.phone), .tabItem(AppTab.phone.rawValue), nil),
        (.store, .tab(.custom), .customTab, .tabBar),
        (.newCompany, .tab(.group), .tabItem(AppTab.group.rawValue), nil),
        (.rankings, .app(.rankings), .appHeader, nil),
        (.insurance, .app(.atlas), .appHeader, nil),
        (.auctions, .app(.marketplace), .appHeader, nil),
        (.marketplace, .app(.marketplace), .appHeader, nil),
        (.invest, .app(.market), .appHeader, nil),
        (.desk, .app(.desk), .appHeader, nil),
        (.luxury, .app(.luxury), .appHeader, nil),
    ]

    static func covers(_ target: String) -> Bool {
        destinations.contains { (d: (feature: LevelFeature, trigger: CoachTrigger, stop: CoachStop, fallback: CoachStop?)) -> Bool in d.feature.rawValue == target }
    }

    static let all: [CoachTour] = destinations.map { (d: (feature: LevelFeature, trigger: CoachTrigger, stop: CoachStop, fallback: CoachStop?)) -> CoachTour in
        CoachTour(id: "hint." + d.feature.rawValue, feature: d.feature, trigger: d.trigger,
                  marks: [CoachMark(stop: d.stop, text: FeatureUnlocks.row(d.feature).hint, fallback: d.fallback)], delay: 0.9)
    }
}

extension GameStore {
    func showsCompanyPage(_ id: Int) -> Bool {
        switch path(for: tab).last {
        case .company(let c)?, .companyAt(let c, _)?, .companyPart(let c, _, _)?: return c == id
        default: return false
        }
    }

    func showsApp(_ app: PhoneApp) -> Bool {
        if case .appTab(let t)? = path(for: tab).last, t.app == app { return true }
        return path(for: tab).last == .app(app)
    }
}

enum TutorialTours {
    private static var allSeen = false

    static var anyUnseen: Bool {
        if allSeen { return false }
        let unseen: Bool = CoachTours.all.contains { (t: CoachTour) -> Bool in !FirstRunFlags.seen(t.key) }
        if !unseen { allSeen = true }
        return unseen
    }
}
