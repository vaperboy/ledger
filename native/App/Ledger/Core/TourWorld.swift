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

    static let decisionPopupSeeded: Bool = enabled && ProcessInfo.processInfo.arguments.contains("-ui-tour-decision-popup")

    static let dayEventsSeeded: Bool = enabled && ProcessInfo.processInfo.arguments.contains("-ui-tour-day-events")

    static let spareMachineSeeded: Bool = enabled && ProcessInfo.processInfo.arguments.contains("-ui-tour-spare-machine")

    static let graceSeeded: Bool = enabled && ProcessInfo.processInfo.arguments.contains("-ui-tour-grace")

    static let lateContractSeeded: Bool = enabled && ProcessInfo.processInfo.arguments.contains("-ui-tour-contract-late")

    static let poorSeeded: Bool = enabled && ProcessInfo.processInfo.arguments.contains("-ui-tour-poor")

    static let cafeManagerSeeded: Bool = enabled && ProcessInfo.processInfo.arguments.contains("-ui-tour-cafe-manager")

    static let companyState: String? = enabled ? ["closed", "bust", "sold", "gone"].first { ProcessInfo.processInfo.arguments.contains("-ui-tour-state-" + $0) } : nil

    static let companySeeded: Bool = enabled && ProcessInfo.processInfo.arguments.contains("-ui-tour-company")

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
        if lateContractSeeded { seedLateContract(store) }
        seedLooks(store)
        if decisionsSeeded { seedDecisions(store) }
        if dayEventsSeeded { seedDayEvents(store) }
        if spareMachineSeeded { seedSpareMachine(store) }
        if graceSeeded { seedGrace(store) }
        if poorSeeded { seedPoor(store) }
        if cafeManagerSeeded { seedCafeManager(store) }
        if companySeeded { seedDeals(store) }
        if let companyState { seedCompanyState(store, companyState) }
        if decisionPopupSeeded { await queueSeededDecision(store) }
    }

    @MainActor private static func seedDeals(_ store: GameStore) {
        guard let e = store.engine, let cafe = e.state.companies.filter({ $0.type == "cafe" && $0.status.isLive }).min(by: { $0.id < $1.id }) else { return }
        if let good = e.supplierGoods(companyID: cafe.id).first(where: { !$0.isCovered }),
           let offer = e.supplierOffers(companyID: cafe.id, good: good.good).first(where: { !$0.isFull }) {
            _ = store.act { $0.supplierChoose(companyID: cafe.id, good: good.good, sellerID: offer.sellerID) }
        }
        guard e.agencyCampaign(companyID: cafe.id) == nil, let budget = e.agencyBudgets(companyID: cafe.id).first else { return }
        let brief = Agencies.Brief(goal: .newCustomers, crowd: .everyone, budget: budget)
        guard let offer = e.agencyOffers(companyID: cafe.id, brief: brief).first else { return }
        _ = store.act { $0.launchCampaign(companyID: cafe.id, brief: brief, offer: offer) }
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

    @MainActor private static func seedCompanyState(_ store: GameStore, _ state: String) {
        guard let e = store.engine, let cafe = e.state.companies.filter({ $0.status.isLive && $0.type == "cafe" }).min(by: { $0.id < $1.id }) else { return }
        if state == "gone" { store.openCompany(Int.max); return }
        _ = store.act { (e: inout GameEngine) -> Void in
            e.update { s, _, _ in
                guard let i = s.companyIndex(cafe.id) else { return }
                if state == "closed" { s.companies[i].status = .closed; s.companies[i].noteClosedByOwner() }
                if state == "bust" { s.companies[i].status = .bust }
                if state == "sold" { s.companies[i].status = .sold }
            }
        }
        store.openCompany(cafe.id)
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

    @MainActor private static func seedLateContract(_ store: GameStore) {
        guard let e = store.engine, !e.state.hasLateContract else { return }
        _ = store.act { (engine: inout GameEngine) -> Bool in
            guard case .success(let id) = engine.signPlotContract(cityID: engine.homeBuildCityID, district: "Outskirts", intendedKind: .house) else { return false }
            engine.update { s, _, _ in
                guard var contract = s.paymentContract(id) else { return }
                contract.state = .late
                contract.overdue = contract.dailyPayment * 7
                contract.lateFees = (contract.contractPrice * 0.01).rounded()
                contract.missedSince = s.contractDay - 7
                contract.lateSince = s.contractDay - 4
                s.storeContract(contract)
            }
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
        guard let e = store.engine, !e.state.messages.contains(where: { !$0.value("tour").isNull }),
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
                if let k = s.messages.firstIndex(where: { $0.id == id }) {
                    s.messages[k].set("ev", a.event.id)
                    s.messages[k].set("cat", a.event.category)
                    s.messages[k].set("tour", true)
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
                                            companyID: company.id, status: "done", handledBy: handler, route: .decision)
            let order: Int = PrivateDeals.announce(&s, company: company, who: "Nora Lund", wayName: "Wedding cake order", units: 12, when: s.week + 4, worth: 4_800, data: d)
            for id in [due, handled, order] {
                if let k = s.messages.firstIndex(where: { $0.id == id }) { s.messages[k].set("tour", true) }
            }
        } }
    }

    @MainActor private static func seedDayEvents(_ store: GameStore) {
        guard let e = store.engine, !e.state.messages.contains(where: { !$0.value("tourday").isNull }),
              let company = e.state.companies.filter({ $0.status == .open }).min(by: { $0.id < $1.id }) else { return }
        _ = store.act { $0.update { s, _, _ in
            let serious: Int = s.postEvent(from: company.name, title: "A big customer is about to leave \(company.name)",
                                           body: "Their buyer says the contract is not worth renewing at today's prices.",
                                           companyID: company.id, tone: "bad",
                                           options: [.option("Offer a better deal", "Keep them and give up some margin."), .option("Let them go", "Keep your prices and lose the customer.")],
                                           expiryDays: 21, event: "tour.serious", severity: .serious, ignore: .lapse("Nobody answered, so the customer left."))
            let normal: Int = s.postEvent(from: company.name, title: "A supplier offers a slower, cheaper delivery for \(company.name)",
                                          body: "Deliveries would take two days longer.",
                                          companyID: company.id, tone: "n",
                                          options: [.option("Take the cheaper delivery", "Lower costs, slower stock."), .option("Keep the current supplier", "No change.")],
                                          expiryDays: 28, event: "tour.normal", severity: .normal, ignore: .lapse("Nobody answered, so the offer lapsed."))
            for (id, kind) in [(serious, "serious"), (normal, "normal")] {
                if let k = s.messages.firstIndex(where: { $0.id == id }) { s.messages[k].set("tourday", kind) }
            }
        } }
    }

    @MainActor static func dayEventID(_ e: GameEngine) -> Int? {
        guard dayEventsSeeded else { return nil }
        return e.needsYou.first { (m: Message) -> Bool in m.value("tourday").string == "normal" }?.id
    }

    @MainActor private static func seedSpareMachine(_ store: GameStore) {
        guard let e = store.engine, e.marketOwnedMachines().allSatisfy({ (m: MarketOwnedMachine) -> Bool in m.state != .idle }),
              let cafe = e.state.companies.filter({ $0.type == "cafe" && $0.status.isLive }).min(by: { $0.id < $1.id }),
              let line = e.state.holdings.used(by: cafe.id, kind: .equipment).compactMap({ (r: HoldingRecord) -> String? in r.detail[MachineDetail.line]?.string }).first else { return }
        _ = store.act { $0.buyEquipmentItem(companyID: cafe.id, equipmentID: line, quantity: 1) }
        guard let ref = store.engine?.state.machines(ofBusiness: cafe.id, line: line).last?.ref else { return }
        _ = store.act { $0.detachFromBusiness(ref) }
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

    func changes(scope: LeaderboardScope) async -> BoardChanges { BoardChanges(mine: 4200) }

    func submissions(scope: LeaderboardScope) async -> [LeaderboardSubmission] {
        let count: Int
        switch scope {
        case .global: count = TourWorld.bots.count
        case .country: count = 5
        case .city: count = 3
        case .friends: count = 0
        }
        return TourWorld.bots.prefix(count).map { (b: TourWorld.Bot) -> LeaderboardSubmission in
            LeaderboardSubmission(playerID: b.id, name: b.name, week: 0, netWorth: b.worth, tradingResult: b.trading, weekProfit: b.worth / 120)
        }
    }
}

final class TourPlayerDealsService: PlayerDealsService {
    var onChange: (() -> Void)?
    let buyerLinkKeys: Set<String> = ["me"]
    func franchiseOffers(today: Int) -> [PlayerDeals.FranchiseListing] { [] }
    func publish(franchise: PlayerDeals.FranchiseListing) {}
    func withdrawFranchise(companyID: Int) {}
    func advance(today: Int) -> [PlayerDealsEvent] { [] }
}
