import SwiftUI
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
    case groupAdd, groupStructure, groupPeople, groupCard
    case venturesHeader, venturesFound, venturesBacking
    case phoneGrid, phoneInbox, phoneBank
    case companyTabs, companyPage
    case appHeader
    case supplierRow, deskOrder, rivalRow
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

    func coachTopStrip(_ stop: CoachStop, height: CGFloat) -> some View {
        overlay(alignment: .top) { Color.clear.frame(height: height).allowsHitTesting(false).coachAnchor(stop) }
    }
}

struct CoachMark: Equatable {
    var stop: CoachStop
    var text: String
    var button: String = ""
    var fallback: CoachStop? = nil

    func anchor(in anchors: [CoachStop: Anchor<CGRect>]) -> Anchor<CGRect>? {
        if let a = anchors[stop] { return a }
        if let f = fallback { return anchors[f] }
        return nil
    }
}

enum CoachTrigger: Equatable {
    case tab(AppTab)
    case unlock(String, AppTab)
    case route(CoachRoute)
}

enum CoachRoute: Equatable {
    case company
    case app(PhoneApp)
}

struct CoachTour {
    var id: String
    var trigger: CoachTrigger
    var marks: [CoachMark]
    var flag: String? = nil
    var delay: Double = 0.6

    var key: String { flag ?? FirstRunFlags.tourFlag(id) }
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

    static let all: [CoachTour] = [
        CoachTour(id: "group", trigger: .tab(.group), marks: [
            CoachMark(stop: .groupAdd, text: "Add a company or franchise here.", button: "Next"),
            CoachMark(stop: .groupPeople, text: "Everyone who works for you.", button: "Next"),
            CoachMark(stop: .groupCard, text: "Open a card to manage it.", button: "Done"),
        ]),
        CoachTour(id: "ventures", trigger: .tab(.projects), marks: [
            CoachMark(stop: .venturesHeader, text: "What your startups are worth.", button: "Next"),
            CoachMark(stop: .venturesFound, text: "Open a startup here.", button: "Next"),
            CoachMark(stop: .venturesBacking, text: "Back other players' startups.", button: "Done"),
        ]),
        CoachTour(id: "phone", trigger: .tab(.phone), marks: [
            CoachMark(stop: .phoneGrid, text: "Every app lives here.", button: "Next"),
            CoachMark(stop: .phoneInbox, text: "Questions waiting for you.", button: "Next"),
            CoachMark(stop: .phoneBank, text: "Your money, bills and loans.", button: "Done"),
        ]),
        CoachTour(id: "custom", trigger: .tab(.custom), marks: [
            CoachMark(stop: .customTab, text: "Pass, plans, gold and boxes.", button: "Done", fallback: .tabBar),
        ]),
        CoachTour(id: "company", trigger: .route(.company), marks: [
            CoachMark(stop: .companyTabs, text: "Overview, Team, Manage, Sales, Stats.", button: "Next"),
            CoachMark(stop: .companyPage, text: "Start on Overview.", button: "Done"),
        ]),
        appTour(.bank),
        appTour(.market),
        appTour(.atlas),
        CoachTour(id: "playerSupplier", trigger: .route(.company), marks: [
            CoachMark(stop: .supplierRow, text: "Suppliers are other players. Open one to see their price and lead time, then choose.", button: "Done"),
        ]),
        CoachTour(id: "playerBuyer", trigger: .route(.company), marks: [
            CoachMark(stop: .deskOrder, text: "This request comes from another player's store. Accept, counter or decline.", button: "Done"),
        ]),
        CoachTour(id: "playerRival", trigger: .route(.app(.market)), marks: [
            CoachMark(stop: .rivalRow, text: "Rivals are players too. Open one to see how they price and how they are doing.", button: "Done"),
        ], delay: 1.5),
    ]

    private static func appTour(_ app: PhoneApp) -> CoachTour {
        CoachTour(id: "app." + app.rawValue, trigger: .route(.app(app)),
                  marks: [CoachMark(stop: .appHeader, text: GameEngine.firstSentence(app.helpText ?? ""), button: "Got it")],
                  flag: FirstRunFlags.appHelp(app.rawValue), delay: 1.2)
    }

    static func coversApp(_ app: PhoneApp) -> Bool {
        all.contains { (t: CoachTour) -> Bool in
            if case .route(.app(let a)) = t.trigger { return a == app }
            return false
        }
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
