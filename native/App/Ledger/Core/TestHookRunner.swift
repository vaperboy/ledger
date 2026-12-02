import Foundation
import SwiftUI
import GameCore
import Simulation

/// Every moment a test or the gallery can fire. Each stage that adds a moment adds its case here.
enum TestEvent: String, CaseIterable {
    case day = "day"
    case week = "week"
    case trophy = "celebration.trophy"
    case milestone = "celebration.milestone"
    case goal = "celebration.goal"
    case toastGood = "toast.good"
    case toastWarn = "toast.warn"
    case unlock = "unlock"
    case reward = "reward"
    case alert = "alert"
    case gameOver = "gameOver"
    case decision = "decision"
    case month = "month"
    case year = "year"
    case morning = "morning"
    case bankLoanApproved = "bank.loanApproved"
    case founding = "founding"
    case foundingFirst = "founding.first"
    case launchLine = "launch"
    case tutorialDone = "tutorial.done"
    case linkSlow = "link.slow"
    case linkOffline = "link.offline"
    case linkReconnecting = "link.reconnecting"

    /// True for events that play the real game forward or change saved state.
    var changesGame: Bool {
        switch self {
        case .day, .week, .alert, .reward, .decision, .month, .year, .morning, .tutorialDone: return true
        default: return false
        }
    }
}

/// Runs the launch arguments and test URLs: opens a named screen, fires a game moment, calms the game.
@MainActor
enum TestHookRunner {
    static func fire(_ event: TestEvent, store: GameStore) -> Bool {
        let week: Int = store.engine?.state.week ?? 0
        switch event {
        case .day:
            store.nextDay()
        case .week:
            _ = store.act { (e: inout GameEngine) -> Void in while e.state.day < 6 { _ = e.nextDay() } }
            store.nextDay()
        case .trophy:
            store.debugCelebrate(Celebration(id: -9001, kind: "trophy", title: "First million", detail: "Your net worth passed one million.", reward: "+250 gold", week: week))
        case .milestone:
            store.debugCelebrate(Celebration(id: -9002, kind: "milestone", title: "Net worth 10 million", detail: "Ten million to your name.", reward: "+500 gold", week: week, art: "milestone.networth"))
        case .goal:
            store.debugCelebrate(Celebration(id: -9003, kind: "goal", title: "Hire a manager", detail: "Your first manager runs a company for you.", reward: "+40 XP", week: week))
        case .toastGood:
            store.tell("Payment received", "£12,400 from Northgate Offices.", tone: "good")
        case .toastWarn:
            store.tell("Cash is low", "Your cash covers four days of costs.", tone: "warn")
        case .unlock:
            store.postSource(.unlock(UnlockPrompt(id: "test.unlock", companyID: 0, featureID: "auctions", title: "Auctions", line: "Sell your artifacts.", target: "")))
        case .reward:
            guard let item = Unlockable(itemID: "outfit.blazer") else { return false }
            store.showRewards("Sent to you", [item])
        case .bankLoanApproved:
            store.events.post(MBEvent(id: "loan.approved.test", level: .moment, family: .dealSigned, title: "Loan approved", text: "Northgate Bank lent you \u{00A3}48,000 over 36 months at 6.40% a year.", amount: 48_000, currencyCode: "GBP", companyID: nil, face: nil, crest: nil, layout: .contract, seal: "Approved", painting: "moment.loan", feel: .momentRise, sound: .momentRise, link: nil, choices: [], messageID: nil))
        case .alert:
            return store.debugAlert()
        case .gameOver:
            TestHooks.shared.showGameOver = true
        case .decision:
            guard let co = store.engine?.state.companies.first(where: { $0.status.isLive }) else { return false }
            store.act { (e: inout GameEngine) -> Void in e.update { s, _, _ in _ = s.addMessage(kind: "decision", from: "Maria Lopez, shop manager", title: "Take on a weekend shift?", body: "Two regulars asked for Saturday hours. It adds a wage and some sales.", companyID: co.id, status: "open", options: [.object(["l": .string("Not now")]), .object(["l": .string("Yes")])], expiresWeek: s.week + 2, route: .decision) } }
        case .month:
            store.act { (e: inout GameEngine) -> Void in for _ in 0..<420 { var probe = e; _ = probe.nextDay(); if probe.pendingReportPrompt()?.kind == .month { return }; if let r = probe.pendingReportPrompt() { probe.dismissReportPrompt(r) }; e = probe } }
            store.nextDay()
        case .year:
            store.act { (e: inout GameEngine) -> Void in for _ in 0..<420 { var probe = e; _ = probe.nextDay(); if probe.pendingReportPrompt()?.kind == .year { return }; if let r = probe.pendingReportPrompt() { probe.dismissReportPrompt(r) }; e = probe } }
            store.nextDay()
        case .linkSlow: OnlineLink.force(.slow)
        case .linkOffline: OnlineLink.force(.offline)
        case .linkReconnecting: OnlineLink.force(.reconnecting)
        case .morning:
            if (store.engine?.state.day ?? 0) >= 6 {
                store.act { (e: inout GameEngine) -> Void in _ = e.nextDay(); if let r = e.pendingReportPrompt() { e.dismissReportPrompt(r) } }
            }
            store.nextDay()
        case .founding:
            return beginSampleFounding(store: store, first: false)
        case .foundingFirst:
            return beginSampleFounding(store: store, first: true)
        case .launchLine:
            LaunchState.shared.phase = .drawing
            LaunchState.shared.arrivalPending = true
        case .tutorialDone:
            store.tutorialFinish()
            store.noteTutorialDone()
        }
        return true
    }

    static weak var online: OnlineSession?

    /// Starts the founding moment for the first company of the showcase game without changing the game.
    private static func beginSampleFounding(store: GameStore, first: Bool) -> Bool {
        guard let e = store.engine, let co = e.state.companies.first(where: { $0.status.isLive }) else { return false }
        let cost: Double = 48_000
        let city: String = e.data.countries.city(co.cityID, preferring: co.countryCode)?.city.name ?? ""
        FoundingCenter.shared.begin(FoundingMoment.Summary(
            companyName: co.name, tradeID: co.type, tradeName: e.data.catalog[co.type]?.name ?? "", cityName: city,
            cost: cost, cashBefore: e.state.cash + cost, cashAfter: e.state.cash, loan: 0, currency: e.homeCurrency,
            dateText: GameCalendar.dateString(week: e.state.week), first: first, companyID: co.id,
            opensLine: first ? "Opens today" : "Opens when set-up is done"), events: store.events)
        return true
    }

    private static func sampleAccountOffer() -> AccountSwitchOffer {
        AccountSwitchOffer(provider: .apple, playerID: "sample", name: "Alex",
                           savedGame: AccountGameInfo(updatedAt: Date(), week: 12, title: "Harbour Cafe"))
    }

    /// Opens the screen a route names. Grammar: words split on ":" (`app:bank`, `company:cafe:customers`, `gallery:popups`).
    static func open(_ route: String, store: GameStore, ent: Entitlements) -> Bool {
        let parts: [String] = route.split(separator: ":", omittingEmptySubsequences: false).map { String($0) }
        guard let head = parts.first else { return false }
        let arg: String? = parts.count > 1 ? parts[1] : nil
        let extra: String? = parts.count > 2 ? parts[2] : nil
        switch head {
        case "home": store.selectTab(.company)
        case "store": store.selectTab(.custom)
        case "group": store.selectTab(.group)
        case "startups":
            store.selectTab(.projects)
            TestHooks.shared.startupsPart = arg ?? "yours"
        case "phone": store.selectTab(.phone)
        case "app":
            guard let arg, let app = PhoneApp(rawValue: arg) else { return false }
            store.selectTab(.phone)
            store.openApp(app)
        case "world":
            let section: WorldSection
            switch arg {
            case "donate": section = .donate
            case "election": section = .election
            case "president": section = .president
            case "record": section = .record
            case "shadow": section = .shadow
            default: return false
            }
            store.selectTab(.phone)
            store.openApp(.world, request: .world(section))
        case "company":
            guard let arg, let id = liveCompanyID(arg, store: store) else { return false }
            store.selectTab(.company)
            store.openCompany(id, section: extra.flatMap { CompanySection(key: $0) })
        case "abroad":
            guard let arg, let id = liveCompanyID(arg, store: store) else { return false }
            store.selectTab(.company)
            store.openCompany(id)
            store.push(.abroad(id))
        case "hire":
            guard let arg, let id = liveCompanyID(arg, store: store) else { return false }
            store.selectTab(.company)
            store.openHire(companyID: id)
        case "entity":
            guard let e = store.engine, let arg else { return false }
            let list: [GroupEntity] = GroupEntities.cached(store) ?? GroupEntities.build(e)
            let section: String? = arg == "trade" ? (parts.count > 3 ? parts[3] : nil) : extra
            let found: GroupEntity?
            if arg == "chain" {
                found = list.first(where: { (g: GroupEntity) -> Bool in g.isChain })
            } else if arg == "trade" {
                found = extra.flatMap { (trade: String) -> GroupEntity? in list.first(where: { (g: GroupEntity) -> Bool in e.state.company(g.companyID)?.type == trade }) }
            } else {
                found = Int(arg).flatMap { (index: Int) -> GroupEntity? in list.indices.contains(index) ? list[index] : nil }
            }
            guard let g = found else { return false }
            store.selectTab(.group)
            store.push(.entity(g.id, GroupSection.from(key: section ?? "overview")))
        case "chain":
            guard let e = store.engine, arg == "first", let s = e.chainSummaries.first else { return false }
            store.selectTab(.group)
            store.push(.chain(s.id))
        case "franchising":
            guard let e = store.engine, let arg,
                  let id = e.state.companies.first(where: { $0.type == arg && $0.status.isLive && e.isFranchisor(companyID: $0.id) })?.id else { return false }
            store.selectTab(.group)
            store.push(.franchising(id))
        case "galleryEmpire":
            guard let arg else { return false }
            store.selectTab(.group)
            store.push(.galleryEmpire(arg))
        case "newCompany": store.push(.newCompany)
        case "market":
            if arg == "invest" {
                store.selectTab(.phone)
                store.openMarket(tab: .invest)
            } else {
                store.push(.market)
            }
        case "suppliers": store.push(.suppliers)
        case "cabinet": store.push(.cabinet)
        case "customise": store.push(.customise)
        case "seasonPass": store.push(.seasonPass)
        case "galleryStates": store.push(.galleryStates)
        case "paywall": ent.paywall = PaywallRequest(title: "Ledger Pro", feature: nil)
        case "gallery":
            TestHooks.shared.gallerySection = arg
            store.selectTab(.phone)
            store.push(.gallery)
        case "gameOver": TestHooks.shared.showGameOver = true
        case "title": TestHooks.shared.forceTitle = true
        case "tutorial":
            store.tutorialReplay()
            store.selectTab(.company)
        case "accountChoice":
            guard let online, online.isSignedIn else { return false }
            online.accountChoice = .chooseGame(sampleAccountOffer())
        case "friends", "chat", "lease":
            store.selectTab(.phone)
            store.openApp(.profile)
        default: return false
        }
        return true
    }

    private static func liveCompanyID(_ trade: String, store: GameStore) -> Int? {
        store.engine?.state.companies.first(where: { $0.type == trade && $0.status.isLive })?.id
    }

    /// Applies the launch arguments once the game is on screen. Does nothing outside the showcase.
    static func runLaunchHooks(store: GameStore, ent: Entitlements) async {
        let hooks: TestHooks = TestHooks.shared
        guard hooks.urlsAllowed else { return }
        hooks.applyWindowSpeed()
        if hooks.calm {
            store.calmDown()
            await MBMotion.sleep(3 / hooks.slow)
            // The second pass catches what Companies queues when it appears.
            store.calmDown()
        }
        if let route = hooks.openRoute { _ = open(route, store: store, ent: ent) }
        if let name = hooks.launchEvent, name.hasPrefix("ev.") {
            try? await Task.sleep(nanoseconds: UInt64(hooks.eventDelay * 1_000_000_000))
            _ = EventGallery.fire(name, store: store)
        } else if let name = hooks.launchEvent, let event = TestEvent(rawValue: name) {
            // Real seconds: tests wait for the event by wall clock.
            try? await Task.sleep(nanoseconds: UInt64(hooks.eventDelay * 1_000_000_000))
            _ = fire(event, store: store)
        }
    }

    /// Handles `ledger://test/...` URLs. Returns true for every such URL so none reaches the sign-in link handler.
    static func handle(_ url: URL, store: GameStore, ent: Entitlements) -> Bool {
        let hooks: TestHooks = TestHooks.shared
        guard hooks.urlsAllowed, url.scheme == "ledger", url.host == "test" else { return false }
        let items: [URLQueryItem] = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        func query(_ name: String) -> String? { items.first(where: { $0.name == name })?.value }
        switch url.path {
        case "/open":
            if let route = query("route") { _ = open(route, store: store, ent: ent) }
        case "/event":
            if let name = query("name"), name.hasPrefix("ev.") { _ = EventGallery.fire(name, store: store) }
            else if let name = query("name"), let event = TestEvent(rawValue: name) { _ = fire(event, store: store) }
        case "/slow":
            if let f = query("factor").flatMap({ Double($0) }) {
                hooks.slow = min(20, max(1, f))
                hooks.applyWindowSpeed()
            }
        case "/reduce":
            switch query("motion") {
            case "on": hooks.reduceMotion = true
            case "off": hooks.reduceMotion = false
            case "system": hooks.reduceMotion = nil
            default: break
            }
        case "/calm":
            store.calmDown()
        default: break
        }
        return true
    }
}
