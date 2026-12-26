import Foundation
import SwiftUI
import GameCore
import Simulation
import Businesses
import Finance

enum TestEvent: String, CaseIterable {
    case day = "day"
    case week = "week"
    case trophy = "celebration.trophy"
    case rank = "celebration.rank"
    case milestone = "celebration.milestone"
    case goal = "celebration.goal"
    case toastGood = "toast.good"
    case toastWarn = "toast.warn"
    case unlock = "unlock"
    case levelUp = "level.up"
    case reward = "reward"
    case alert = "alert"
    case gameOver = "gameOver"
    case decision = "decision"
    case bankLoanApproved = "bank.loanApproved"
    case setUpFinish = "setup.finish"
    case setUpHalf = "setup.half"
    case setUpReady = "setup.ready"
    case launchLine = "launch"
    case tutorialDone = "tutorial.done"
    case linkSlow = "link.slow"
    case linkOffline = "link.offline"
    case linkReconnecting = "link.reconnecting"
    case seasonReady = "season.ready"
    case seasonPass = "season.pass"
    case seasonLastDays = "season.last"

    var changesGame: Bool {
        switch self {
        case .day, .week, .levelUp, .alert, .reward, .decision, .tutorialDone, .setUpFinish, .setUpHalf, .setUpReady, .seasonReady, .seasonPass, .seasonLastDays: return true
        default: return false
        }
    }
}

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
            store.debugCelebrate(Celebration(id: -9001, kind: "trophy", title: "First million", detail: "Your net worth passed one million.", reward: "+5 gold", week: week))
        case .rank:
            store.debugCelebrate(Celebration(id: -9004, kind: "milestone", title: "New rank: Shopkeeper", detail: "Next: Trader at level 8", reward: "Title: Shopkeeper", week: week, art: "milestone.rank", tier: 2))
        case .milestone:
            store.debugCelebrate(Celebration(id: -9002, kind: "milestone", title: "Net worth 10 million", detail: "Ten million to your name.", reward: "+500 gold", week: week, art: "milestone.networth"))
        case .goal:
            store.debugCelebrate(Celebration(id: -9003, kind: "goal", title: "Hire a manager", detail: "Your first manager runs a company for you.", reward: "+40 XP", week: week))
        case .toastGood:
            store.tell("Payment received", "£12,400 from Northgate Offices.", tone: "good")
        case .toastWarn:
            store.tell("Cash is low", "Your cash covers four days of costs.", tone: "warn")
        case .unlock:
            store.postSource(.unlock(UnlockPrompt(id: "test.unlock", companyID: 0, featureID: "auctions", title: "Auctions", line: "Sell your artifacts.", hint: "List a piece or bid on one.", target: "")))
        case .levelUp:
            guard let level = store.engine?.playerLevel.level else { return false }
            store.adminSetLevel(level + 1)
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
        case .linkSlow: OnlineLink.force(.slow)
        case .linkOffline: OnlineLink.force(.offline)
        case .linkReconnecting: OnlineLink.force(.reconnecting)
        case .setUpHalf:
            return setUpCompany(store, through: [.place, .equipment]) != nil
        case .setUpReady:
            return setUpCompany(store, through: [.place, .equipment, .sell, .goods, .team, .other]) != nil
        case .setUpFinish:
            guard let id = setUpCompany(store, through: [.place, .equipment, .sell, .goods, .team, .other]) else { return false }
            store.act { (e: inout GameEngine) -> Void in _ = e.openDoors(companyID: id) }
        case .launchLine:
            LaunchState.shared.reload()
        case .tutorialDone:
            store.tutorialFinish()
            store.noteTutorialDone()
        case .seasonReady: SeasonModel.shared.stage(tiers: 14, premium: false)
        case .seasonPass: SeasonModel.shared.stage(tiers: 14, premium: true)
        case .seasonLastDays: SeasonModel.shared.stage(tiers: 40, premium: true, daysLeft: 5)
        }
        return true
    }

    static weak var online: OnlineSession?

    private static func setUpCompany(_ store: GameStore, through kinds: Set<SetUpStep.Kind>) -> Int? {
        guard let id = store.engine?.state.companies.first(where: { $0.status == .setup })?.id else { return nil }
        for _ in 0..<12 {
            guard let step = store.engine?.companySetUp(companyID: id)?.next, kinds.contains(step.kind) else { break }
            store.act { (e: inout GameEngine) -> Void in finish(&e, companyID: id, step: step) }
        }
        return id
    }

    private static func finish(_ e: inout GameEngine, companyID id: Int, step: SetUpStep) {
        _ = e.takeStartLoan(companyID: id)
        switch step.kind {
        case .place:
            e.update { s, data, _ in
                guard let co = s.company(id), let bd = data.catalog[co.type] else { return }
                let listings = CompanySetup.listings(for: co, bd, World(state: s, data: data))
                if !listings.isEmpty { _ = CompanySetup.setPremises(&s, companyID: id, listing: listings[min(2, listings.count - 1)], data: data) }
            }
        case .equipment:
            guard let equipment = step.equipmentID else { return }
            e.update { s, data, _ in _ = CompanySetup.buyEquipment(&s, companyID: id, equipmentID: equipment, quantity: 1, data: data) }
        case .sell:
            if let choice = e.salesItemChoices(companyID: id).first(where: { !$0.isOffered && $0.reason == nil }) { _ = e.setItemOffered(companyID: id, itemID: choice.id, on: true) }
        case .goods: _ = e.orderOpeningStock(companyID: id)
        case .team:
            e.update { s, data, _ in
                guard let co = s.company(id), let bd = data.catalog[co.type], let need = CompanySetup.minimumTeam(co, bd) else { return }
                _ = CompanySetup.hireTeam(&s, companyID: id, needs: [need], data: data)
            }
        case .other: break
        }
    }

    private static func placeCompany(_ state: String, store: GameStore) -> Int? {
        guard let e = store.engine else { return nil }
        if state == "owned" { return ownedPlaceCompany(store) }
        guard let cafe = e.state.companies.filter({ $0.type == "cafe" && $0.status.isLive }).map(\.id).min() else { return nil }
        _ = store.act { (engine: inout GameEngine) -> Bool in
            engine.update { s, _, _ in
                guard let i = s.companyIndex(cafe) else { return }
                if state == "well" || state == "full" {
                    let units: Double = state == "full" ? 1000 : 700
                    s.companies[i].lastWeek = WeekResult(units: units, revenue: units * 5, accountRevenue: 0, cogs: units * 2, demand: units, capacity: 1000, utilization: units / 1000, bottleneck: nil)
                    var months: [ActivityMonth] = s.companies[i].activityHistory
                    if months.isEmpty { months = [ActivityMonth(monthIndex: 0, revenue: 40_000, profit: 9_000)] }
                    months[months.count - 1].profit = abs(months[months.count - 1].profit) + 9_000
                    s.companies[i].activityHistory = months
                }
                if state == "late", var lease = PremisesLease.lease(s, businessID: cafe) {
                    lease.arrears = lease.monthlyRent
                    lease.missedPayments = 1
                    s.replaceLease(lease)
                }
            }
            return true
        }
        return cafe
    }

    private static func ownedPlaceCompany(_ store: GameStore) -> Int? {
        let made: Int?? = store.act { (engine: inout GameEngine) -> Int? in
            engine.update { s, _, _ in Payments.playerReceives(&s, 3_000_000, label: "Tour funds") }
            guard case .success(let out) = engine.startCompanyChoosingPremises(tradeID: "cafe", cityID: engine.state.player.cityID, size: 1, name: nil,
                                                                             pick: .init(listingIndex: 0, buy: true)) else { return nil }
            engine.update { s, _, _ in if let i = s.companyIndex(out.companyID) { s.companies[i].status = .open } }
            return out.companyID
        }
        return made ?? nil
    }

    private static func sampleAccountOffer() -> AccountSwitchOffer {
        AccountSwitchOffer(provider: .apple, playerID: "sample", name: "Alex",
                           savedGame: AccountGameInfo(updatedAt: Date(), week: 30, title: "Harbour Cafe", day: 3, netWorth: 4_200_000, countryCode: "UK", company: "Harbour Cafe", player: "Alex",
                                                      shops: [AccountShop(name: "Harbour Cafe", trade: "cafe"), AccountShop(name: "Lunde Bakery", trade: "bakery"), AccountShop(name: "Clear Homes", trade: "cleaning")],
                                                      shopCount: 3))
    }

    static func open(_ route: String, store: GameStore, ent: Entitlements) -> Bool {
        let parts: [String] = route.split(separator: ":", omittingEmptySubsequences: false).map { String($0) }
        guard let head = parts.first else { return false }
        let arg: String? = parts.count > 1 ? parts[1] : nil
        let extra: String? = parts.count > 2 ? parts[2] : nil
        switch head {
        case "home": store.selectTab(.company)
        case "store": store.selectTab(.custom)
        case "group": store.selectTab(.group)
        case "phone": store.selectTab(.phone)
        case "payAsk": return store.act { $0.sampleStaffAsksForPay() } == true
        case "app":
            guard let arg, let link = PhoneLink(key: arg) else { return false }
            store.selectTab(NavRoute.app(link.app).homeTab)
            store.open(link)
        case "stats":
            store.selectTab(.phone)
            store.openApp(.profile, request: .stats)
        case "bank":
            guard let tab = BankTab(rawValue: (extra ?? "account").capitalized) else { return false }
            store.selectTab(.phone)
            store.openBank(tab: tab)
        case "world":
            let section: WorldSection
            switch arg {
            case "overview": section = .overview
            case "donate": section = .donate
            case "election": section = .election
            case "president": section = .president
            case "record": section = .record
            case "shadow": section = .shadow
            default: return false
            }
            store.selectTab(.phone)
            store.openApp(.admin, request: .world(section))
        case "company":
            guard let arg, let id = liveCompanyID(arg, store: store) else { return false }
            store.selectTab(.company)
            store.openCompany(id, section: extra.flatMap { CompanySection(key: $0) })
        case "abroad":
            guard let arg, let id = liveCompanyID(arg, store: store) else { return false }
            store.selectTab(.company)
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
            if arg == "locations" {
                found = list.first(where: { (g: GroupEntity) -> Bool in e.state.locationCount(ofBusiness: g.companyID) > 1 })
            } else if arg == "trade" {
                found = extra.flatMap { (trade: String) -> GroupEntity? in list.first(where: { (g: GroupEntity) -> Bool in e.state.company(g.companyID)?.type == trade }) }
            } else {
                found = Int(arg).flatMap { (index: Int) -> GroupEntity? in list.indices.contains(index) ? list[index] : nil }
            }
            guard let g = found else { return false }
            store.selectTab(.group)
            store.push(.entity(g.id, GroupSection.from(key: section ?? "overview")))
        case "cityOffer":
            guard let state = store.engine?.state else { return false }
            let town = CityKey(countryCode: state.homeCountryCode, cityID: state.player.cityID)
            guard let place = store.cityMapSummary(town)?.read?.places.first(where: { (p: CityPlaceRead) -> Bool in
                p.status == .free && (p.place.floorM2 == 0 || p.place.kind == .house)
            }) else { return false }
            store.push(.cityPlace(countryCode: town.countryCode, cityID: town.cityID, placeID: place.id))
        case "place":
            guard let arg, let id = placeCompany(arg, store: store),
                  let building = store.engine?.locationLines(companyID: id).first(where: { $0.isFlagship })?.building.id else { return false }
            store.selectTab(.company, resetRoot: true)
            store.push(.businessPlace(id, building))
        case "franchises":
            store.push(.franchises)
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
                store.openMarket(companyID: nil)
            }
        case "shelf": store.openProfile()
        case "box":
            guard let arg, let kind = BoxKind(rawValue: arg) else { return false }
            store.push(.box(kind))
        case "customise": store.push(.customise)
        case "seasonPass": store.openGoals(tab: .pass)
        case "galleryStates": store.push(.galleryStates)
        case "plans": store.push(.storePage(.plans), here: true)
        case "gallery":
            TestHooks.shared.gallerySection = arg
            store.selectTab(.phone)
            store.push(.gallery)
        case "gameOver": TestHooks.shared.showGameOver = true
        case WhatsNewCenter.route:
            store.selectTab(.company, resetRoot: true)
            WhatsNewCenter.shared.preview()
        case "title": LaunchState.shared.note(.asked)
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

    private static var settled = false
    private static var waitingEvents: [String] = []

    private static func fire(named name: String, store: GameStore) {
        if name.hasPrefix("ev.") { _ = TestHooks.fireGalleryEvent(name, store: store) }
        else if let event = TestEvent(rawValue: name) { _ = fire(event, store: store) }
    }

    static func runLaunchHooks(store: GameStore, ent: Entitlements) async {
        let hooks: TestHooks = TestHooks.shared
        guard hooks.urlsAllowed else { return }
        defer {
            settled = true
            let names: [String] = waitingEvents
            waitingEvents = []
            for name in names { fire(named: name, store: store) }
        }
        hooks.applyWindowSpeed()
        if MockOnlineService.previewAdmin { store.applyAdminLevels(true) }
        if hooks.calm {
            store.calmDown()
            await MBMotion.sleep(3 / hooks.slow)
            store.calmDown()
        }
        if let route = hooks.openRoute { _ = open(route, store: store, ent: ent) }
        if let name = hooks.launchEvent {
            try? await Task.sleep(nanoseconds: UInt64(hooks.eventDelay * 1_000_000_000))
            fire(named: name, store: store)
        }
    }

    static func handle(_ url: URL, store: GameStore, ent: Entitlements) -> Bool {
        let hooks: TestHooks = TestHooks.shared
        guard hooks.urlsAllowed, url.scheme == "ledger", url.host == "test" else { return false }
        let items: [URLQueryItem] = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        func query(_ name: String) -> String? { items.first(where: { $0.name == name })?.value }
        switch url.path {
        case "/open":
            if let route = query("route") { _ = open(route, store: store, ent: ent) }
        case "/event":
            guard let name = query("name") else { break }
            if settled { fire(named: name, store: store) } else { waitingEvents.append(name) }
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
