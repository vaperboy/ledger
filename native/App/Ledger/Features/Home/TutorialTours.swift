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
    case nextDay, homeCompany
    case firstPick, firstItemRow, itemPrice, goalCard, inboxGuided
    case tabBar, customTab, tabItem(String)
    case groupCard
    case phoneInbox
    case companyTabs
    case appHeader
}

struct CoachAnchorKey: PreferenceKey {
    static let defaultValue: [CoachStop: Anchor<CGRect>] = [:]
    static func reduce(value: inout [CoachStop: Anchor<CGRect>], nextValue: () -> [CoachStop: Anchor<CGRect>]) {
        value.merge(nextValue()) { (_: Anchor<CGRect>, new: Anchor<CGRect>) -> Anchor<CGRect> in new }
    }
}

extension View {
    func coachAnchor(_ stop: CoachStop, enabled: Bool = true) -> some View {
        anchorPreference(key: CoachAnchorKey.self, value: .bounds) { (a: Anchor<CGRect>) -> [CoachStop: Anchor<CGRect>] in
            enabled ? [stop: a] : [:]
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
        let phone: CoachStop = .tabItem(AppTab.phone.rawValue)
        switch step {
        case .openCompany:
            return [
                CoachMark(stop: .homeCompany, text: "Open your company."),
                CoachMark(stop: .groupCard, text: "Open your company."),
                CoachMark(stop: home, text: "Go Home to find your company."),
            ]
        case .setPrice:
            return [
                CoachMark(stop: .itemPrice, text: "Set your price, then save."),
                CoachMark(stop: .firstPick, text: "Pick what you sell first."),
                CoachMark(stop: .firstItemRow, text: "Tap your product to price it."),
                CoachMark(stop: .companyTabs, text: "Tap Sales to find your product."),
                CoachMark(stop: .homeCompany, text: "Open your company to set a price."),
                CoachMark(stop: home, text: "Go Home, then open your company."),
            ]
        case .nextDay:
            return [
                CoachMark(stop: .nextDay, text: "Play the day: tap Next day."),
                CoachMark(stop: home, text: "Go Home to play the day."),
            ]
        case .openInbox:
            return [
                CoachMark(stop: .phoneInbox, text: "Open the Inbox."),
                CoachMark(stop: phone, text: "Your Inbox is on the Phone."),
            ]
        case .readInbox:
            return [
                CoachMark(stop: .inboxGuided, text: "Read a message."),
                CoachMark(stop: .phoneInbox, text: "Open the Inbox to read it."),
                CoachMark(stop: phone, text: "Your Inbox is on the Phone."),
            ]
        case .claimGoal:
            return [
                CoachMark(stop: .goalCard, text: "Claim your reward."),
                CoachMark(stop: home, text: "Go Home: a reward is ready."),
            ]
        }
    }

    private static let destinations: [(feature: LevelFeature, trigger: CoachTrigger, stop: CoachStop, fallback: CoachStop?)] = [
        (.phone, .tab(.phone), .tabItem(AppTab.phone.rawValue), nil),
        (.store, .tab(.custom), .customTab, .tabBar),
        (.newCompany, .tab(.group), .tabItem(AppTab.group.rawValue), nil),
        (.ventures, .tab(.projects), .tabItem(AppTab.projects.rawValue), nil),
        (.goals, .app(.goals), .appHeader, nil),
        (.bank, .app(.bank), .appHeader, nil),
        (.profile, .app(.profile), .appHeader, nil),
        (.rankings, .app(.rankings), .appHeader, nil),
        (.insurance, .app(.atlas), .appHeader, nil),
        (.auctions, .app(.marketplace), .appHeader, nil),
        (.marketplace, .app(.marketplace), .appHeader, nil),
        (.techpro, .app(.techPro), .appHeader, nil),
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
