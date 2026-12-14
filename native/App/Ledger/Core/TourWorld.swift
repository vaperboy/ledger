import Foundation
import GameCore
import Businesses
import Simulation
import Events
import Finance
import Property

enum TourWorld {
    struct Bot {
        var id: String
        var name: String
        var worth: Double
        var trading: Double
    }

    static let enabled: Bool = {
        let a: [String] = ProcessInfo.processInfo.arguments
        return a.contains("-showcase") && a.contains("-ui-tour-world")
    }()

    static let buildFunded: Bool = enabled && ProcessInfo.processInfo.arguments.contains("-ui-tour-build-funds")

    static let buildSeeded: Bool = enabled && ProcessInfo.processInfo.arguments.contains("-ui-tour-build")

    static let decisionsSeeded: Bool = enabled && ProcessInfo.processInfo.arguments.contains("-ui-tour-decisions")

    static let decisionConfirmSeeded: Bool = enabled && ProcessInfo.processInfo.arguments.contains("-ui-tour-decision-confirm")

    static let decisionPopupSeeded: Bool = enabled && ProcessInfo.processInfo.arguments.contains("-ui-tour-decision-popup")

    static let graceSeeded: Bool = enabled && ProcessInfo.processInfo.arguments.contains("-ui-tour-grace")

    static let poorSeeded: Bool = enabled && ProcessInfo.processInfo.arguments.contains("-ui-tour-poor")

    static let cafeManagerSeeded: Bool = enabled && ProcessInfo.processInfo.arguments.contains("-ui-tour-cafe-manager")

    static let bots: [Bot] = [
        Bot(id: "bot-1", name: "Mara Ito", worth: 91_000_000, trading: 1_450_000),
        Bot(id: "bot-2", name: "Tomas Reyes", worth: 74_500_000, trading: -380_000),
        Bot(id: "bot-3", name: "Priya Nair", worth: 52_300_000, trading: 920_000),
        Bot(id: "bot-4", name: "Jonas Lund", worth: 38_800_000, trading: 210_000),
        Bot(id: "bot-5", name: "Ines Duarte", worth: 21_400_000, trading: -95_000),
        Bot(id: "bot-6", name: "Kofi Mensah", worth: 12_900_000, trading: 640_000),
        Bot(id: "bot-7", name: "Lena Vogt", worth: 7_100_000, trading: 40_000),
        Bot(id: "bot-8", name: "Owen Hale", worth: 3_600_000, trading: -12_000)
    ]

    static let boxes: [BoxKind: Int] = [.free: 1, .grand: 6, .elite: 6]

    @MainActor static var boxesSeeded = false

    static func companyListing(today: Int) -> PlayerDeals.CompanyListing {
        var l = PlayerDeals.CompanyListing(id: "tour-listing-1", ownerID: "bot-3", ownerName: "Priya Nair", profileCode: "PRN-3482", linkKey: "bot-3",
                                           companyName: "Nair Roastery", tradeID: "cafe", cityID: "", countryCode: "", size: 1, yearlyRevenue: 410_000,
                                           yearlyProfit: 62_000, staff: 6, reputation: 62, weeksTrading: 80, askPrice: 380_000, expiresDay: today + 30)
        l.reportedValue = 380_000
        return l
    }

    @MainActor static func seed(_ store: GameStore) async {
        guard enabled else { return }
        var waited = 0
        while store.engine == nil && waited < 100 {
            try? await Task.sleep(for: .milliseconds(200))
            waited += 1
        }
        guard store.engine != nil else { return }
        openAllCompanies(store)
        seedStaff(store)
        seedManager(store)
        seedCover(store)
        seedClaim(store)
        if buildFunded { seedBuildFunds(store) }
        if buildSeeded { seedBuilding(store) }
        seedLooks(store)
        if decisionsSeeded { seedDecisions(store) }
        if decisionConfirmSeeded { seedLargeDecision(store) }
        if graceSeeded { seedGrace(store) }
        if poorSeeded { seedPoor(store) }
        if cafeManagerSeeded { seedCafeManager(store) }
        if decisionPopupSeeded { await queueSeededDecision(store) }
    }

    @MainActor private static func seedCafeManager(_ store: GameStore) {
        guard let e = store.engine, let cafe = e.state.companies.filter({ $0.status.isLive && $0.type == "cafe" }).min(by: { $0.id < $1.id }), cafe.managerID == nil else { return }
        let searched: [Person]?? = store.act { $0.searchManagers(companyID: cafe.id) }
        let found: [Person] = (searched ?? nil) ?? []
        for p in found where store.engine?.state.company(cafe.id)?.managerID == nil {
            let answer: ManagerModel.HireResult? = store.act { $0.hireManager(personID: p.id, companyID: cafe.id, monthlyWage: p.askingMonthlyWage) }
            if case .countered(let counter) = answer {
                _ = store.act { $0.hireManager(personID: p.id, companyID: cafe.id, monthlyWage: counter.amount) }
            }
        }
    }

    @MainActor private static func seedPoor(_ store: GameStore) {
        _ = store.act { (e: inout GameEngine) -> Void in
            e.update { s, _, _ in
                Payments.playerPays(&s, max(0, Payments.liquid(s) - 1_000), label: "Tour spend")
            }
        }
    }

    @MainActor private static func seedGrace(_ store: GameStore) {
        _ = store.act { (e: inout GameEngine) -> Void in
            e.update { s, _, _ in
                Payments.playerPays(&s, max(0, s.cash + s.overdraftLimit) + 5_000, label: "Tour debt")
                Banking.startGrace(&s)
            }
        }
    }

    @MainActor private static func seedLooks(_ store: GameStore) {
        SeasonModel.shared.grantOwned("screen.citynight")
        SeasonModel.shared.grantOwned("screen.sand")
        SeasonModel.shared.grantOwned("backdrop.marble")
        SeasonModel.shared.own("gold.backdrop.slate")
        SeasonModel.shared.equip("screen.sand", replacing: true)
        guard let e = store.engine, let gym = e.state.companies.first(where: { $0.type == "gym" && $0.status.isLive }), e.companyBackdrop(companyID: gym.id).isEmpty else { return }
        SeasonModel.shared.own("gold.backdrop.brickloft")
        _ = store.act { $0.setCompanyBackdrop(companyID: gym.id, id: "gold.backdrop.brickloft") }
    }

    @MainActor private static func seedBuildFunds(_ store: GameStore) {
        guard let e = store.engine, e.buildOverview().isEmpty, e.state.cash < 1_500_000 else { return }
        _ = store.act { $0.update { s, _, _ in Payments.playerReceives(&s, 2_000_000, label: "Tour funds") } }
    }

    @MainActor private static func seedBuilding(_ store: GameStore) {
        guard let e = store.engine, e.buildOverview().isEmpty else { return }
        _ = store.act { (engine: inout GameEngine) -> Bool in
            guard case .success(let plot) = engine.buyPlot(cityID: engine.homeBuildCityID, district: "Outskirts", intendedKind: .house),
                  case .success(let project) = engine.startBuild(plot: plot, kind: .house, floors: 1, mode: .projectManager) else { return false }
            engine.runBuildWeeks((engine.buildProject(project)?.weeksLeft ?? 40) + 2)
            return true
        }
    }

    @MainActor private static func seedClaim(_ store: GameStore) {
        guard let e = store.engine, e.claimableGoals.isEmpty else { return }
        _ = store.act { $0.update { s, _, _ in
            if s.rest["ldr"] == nil { s.rest["ldr"] = .object(["done": .object([:])]) }
            let goals: [PlayerGoals.LadderGoal] = PlayerGoals.ladder(s) ?? []
            guard let goal = goals.first(where: { !$0.done && $0.id != "M10" }) ?? goals.first(where: { $0.done }) else { return }
            var root: JSONValue = s.rest["ldr"] ?? .object([:])
            var done: JSONValue = root["done"]
            done[goal.id] = .object(["w": .number(Double(s.week)), "u": .number(1)])
            root["done"] = done
            s.rest["ldr"] = root
        } }
    }

    @MainActor private static func seedDecisions(_ store: GameStore) {
        guard let e = store.engine, !e.state.inbox.contains(where: { !$0.value("tour").isNull }),
              let company = e.state.companies.filter({ $0.status == .open }).min(by: { $0.id < $1.id }) else { return }
        let asks: [(event: GameEvent, weeks: Int)] = [("g_it", 0), ("g_supply", 1), ("g_late", 1)].compactMap { (p: (String, Int)) -> (event: GameEvent, weeks: Int)? in
            e.events[p.0].map { (event: $0, weeks: p.1) }
        }
        let handler: String = company.managerID.flatMap { e.state.people[$0]?.name } ?? "Your manager"
        _ = store.act { $0.update { s, d, _ in
            for a in asks {
                let options: [JSONValue] = a.event.options.map { (o: GameEvent.Option) -> JSONValue in
                    .object(["l": .string(o.label), "d": .string(o.detail), "fx": o.effects])
                }
                let id: Int = s.addMessage(kind: "decision", from: company.name, title: a.event.text.replacingOccurrences(of: "{n}", with: company.name), body: "",
                                           companyID: company.id, tone: a.event.tone, status: "open", options: options, expiresWeek: s.week + a.weeks, route: .decision)
                if let k = s.inbox.firstIndex(where: { $0.id == id }) {
                    s.inbox[k].set("ev", a.event.id)
                    s.inbox[k].set("cat", a.event.category)
                    s.inbox[k].set("tour", true)
                }
            }
            let owed: Double = 2_400
            s.tax.pending = owed
            let due: Int = s.addMessage(kind: "ask", from: "Tax office", title: "Tax bill still to settle",
                                        body: "Part of last year's personal tax is still owed. Choose how to settle it.",
                                        tone: "bad", status: "open",
                                        options: [.option("Sell investments", "Funds, shares and crypto are sold for as much as it takes."),
                                                  .option("Loan against your companies", "A bank loan secured on your share of the companies you own, over 5 years."),
                                                  .option("Payment plan", "The tax office lets you pay in 12 monthly instalments, with interest.")],
                                        action: PersonalFinance.dueAction, data: .object(["owed": .number(owed)]), expiresWeek: s.week + 2, route: .decision)
            let handled: Int = s.addMessage(from: company.name, title: "A late delivery was sorted out",
                                            body: "The supplier delivered two days late. Stock was moved between shelves, so no sale was lost.",
                                            companyID: company.id, status: "done", handledBy: handler, route: .inbox)
            let order: Int = PrivateDeals.announce(&s, company: company, who: "Nora Lund", wayName: "Wedding cake order", units: 12, when: s.week + 4, worth: 4_800, data: d)
            for id in [due, handled, order] {
                if let k = s.inbox.firstIndex(where: { $0.id == id }) { s.inbox[k].set("tour", true) }
            }
        } }
    }

    @MainActor private static func seedLargeDecision(_ store: GameStore) {
        guard let e = store.engine, let event = e.events["g_it"],
              let company = e.state.companies.filter({ $0.status == .open }).min(by: { $0.id < $1.id }) else { return }
        _ = store.act { $0.update { s, _, _ in
            let options: [JSONValue] = event.options.enumerated().map { (i: Int, o: GameEvent.Option) -> JSONValue in
                .object(["l": .string(o.label), "d": .string(o.detail), "fx": i == 0 ? .object(["cash": .number(-60_000)]) : o.effects])
            }
            let id: Int = s.addMessage(kind: "decision", from: company.name, title: event.text.replacingOccurrences(of: "{n}", with: company.name), body: "",
                                       companyID: company.id, tone: event.tone, status: "open", options: options, expiresWeek: s.week + 3, route: .decision)
            if let k = s.inbox.firstIndex(where: { $0.id == id }) {
                s.inbox[k].set("ev", event.id)
                s.inbox[k].set("cat", event.category)
                s.inbox[k].set("tour", true)
            }
        } }
    }

    @MainActor private static func queueSeededDecision(_ store: GameStore) async {
        for _ in 0..<24 {
            try? await Task.sleep(for: .milliseconds(500))
            guard store.decisionQueue.isEmpty,
                  let id = store.engine?.needsYou.first(where: { !$0.value("tour").isNull && $0.actionID != PersonalFinance.dueAction })?.id else { continue }
            store.decisionQueue = [.message(id)]
        }
    }

    @MainActor private static func seedCover(_ store: GameStore) {
        guard let e = store.engine, let company = e.state.companies.first(where: { $0.status.isLive }),
              let cover = e.coverageOverview(companyID: company.id), cover.activeCount == 0, let policy = cover.policies.first else { return }
        _ = store.act { $0.buyInsurance(companyID: company.id, product: policy.id, receiptCompanyID: company.id) }
    }

    @MainActor private static func seedStaff(_ store: GameStore) {
        guard let e = store.engine, let cafe = e.state.companies.first(where: { $0.type == "cafe" && $0.status == .open }), e.state.staff(of: cafe).isEmpty else { return }
        var personID: Int = 0
        _ = store.act { $0.update { s, d, _ in
            let p = Hiring.generateCandidate(role: "barista", company: s.company(cafe.id), tier: "mid", state: &s, data: d)
            s.people[p.id] = p
            personID = p.id
        } }
        guard let ask = store.engine?.state.people[personID]?.askingMonthlyWage else { return }
        _ = store.act { $0.hire(personID: personID, companyID: cafe.id, monthlyWage: ask) }
    }

    @MainActor private static func seedManager(_ store: GameStore) {
        guard let e = store.engine, let first = e.state.companies.filter({ $0.status.isLive && !["cafe", "factory"].contains($0.type) }).min(by: { $0.id < $1.id }), first.managerID == nil else { return }
        let searched: [Person]?? = store.act { $0.searchManagers(companyID: first.id) }
        let found: [Person] = (searched ?? nil) ?? []
        for p in found where store.engine?.state.company(first.id)?.managerID == nil {
            let answer: ManagerModel.HireResult? = store.act { $0.hireManager(personID: p.id, companyID: first.id, monthlyWage: p.askingMonthlyWage) }
            if case .countered(let counter) = answer {
                _ = store.act { $0.hireManager(personID: p.id, companyID: first.id, monthlyWage: counter.amount) }
            }
        }
    }

    @MainActor private static func openAllCompanies(_ store: GameStore) {
        guard let e = store.engine else { return }
        let waiting: [Int] = e.state.companies.filter { $0.status == .setup }.map { $0.id }
        for id in waiting {
            _ = store.act { $0.update { s, _, _ in if let i = s.companyIndex(id) { s.companies[i].status = .open } } }
        }
    }
}

struct TourLeaderboardService: LeaderboardService {
    func publish(_ mine: LeaderboardSubmission) async {}

    func submissions(scope: LeaderboardScope) async -> [LeaderboardSubmission] {
        let count: Int
        switch scope {
        case .global: count = TourWorld.bots.count
        case .country: count = 5
        case .city: count = 3
        }
        return TourWorld.bots.prefix(count).map { (b: TourWorld.Bot) -> LeaderboardSubmission in
            LeaderboardSubmission(playerID: b.id, name: b.name, week: 0, netWorth: b.worth, tradingResult: b.trading)
        }
    }
}

final class TourPlayerDealsService: PlayerDealsService {
    var onChange: (() -> Void)?
    let buyerLinkKeys: Set<String> = ["me"]
    private var offered: Set<String> = []
    private var counter = 0

    var offeredListings: Set<String> { offered }

    func franchiseOffers(today: Int) -> [PlayerDeals.FranchiseListing] { [] }
    func companyOffers(today: Int) -> [PlayerDeals.CompanyListing] { [TourWorld.companyListing(today: today)] }
    func publish(franchise: PlayerDeals.FranchiseListing) {}
    func withdrawFranchise(companyID: Int) {}
    func publish(company: PlayerDeals.CompanyListing) {}
    func withdrawCompany(companyID: Int) {}
    func advance(today: Int) -> [PlayerDealsEvent] { [] }

    func sendOffer(listingID: String, price: Double, cash: Double) async throws -> String {
        counter += 1
        offered.insert(listingID)
        onChange?()
        return "tour-deal-\(counter)"
    }
}
