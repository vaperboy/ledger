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

    static let graceSeeded: Bool = enabled && ProcessInfo.processInfo.arguments.contains("-ui-tour-grace")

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

    static let boxes: [BoxKind: Int] = [.free: 1, .grand: 1, .elite: 1]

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
        seedSupply(store)
        seedDesk(store)
        seedCover(store)
        seedClaim(store)
        if buildFunded { seedBuildFunds(store) }
        if buildSeeded { seedBuilding(store) }
        seedLooks(store)
        if decisionsSeeded { seedDecisions(store) }
        if graceSeeded { seedGrace(store) }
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
        SeasonModel.shared.grantOwned("screen.brickloft")
        SeasonModel.shared.equip("screen.citynight", replacing: true)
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
        _ = store.act { $0.update { s, _, _ in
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
            for id in [due, handled] {
                if let k = s.inbox.firstIndex(where: { $0.id == id }) { s.inbox[k].set("tour", true) }
            }
        } }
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

    @MainActor private static func seedSupply(_ store: GameStore) {
        let market: SupplyMarketStore = SupplyMarketStore.shared
        market.sync(store)
        var signed = false
        for tradeID in ["cafe", "factory"] {
            guard let e = store.engine, let company = e.state.companies.first(where: { $0.type == tradeID && $0.status == .open }) else { continue }
            let today: Int = SupplyMarketStore.today(e)
            var pairs: [(row: SupplyRow, listing: SupplyListing)] = []
            for row in e.supplyLines(companyID: company.id).flatMap({ (g: SupplyGroup) -> [SupplyRow] in g.rows }) {
                for l in market.service.listings(lineID: row.id)
                where e.playerSupplyAllowed(companyID: company.id, listing: l) && e.playerSupplyFit(companyID: company.id, listing: l, today: today) != .cannot {
                    pairs.append((row, l))
                }
            }
            guard let first = pairs.first else { continue }
            let units: Int = max(first.listing.minOrder, min(first.row.need, SupplyGuards.effectiveCapacity(first.listing) - first.listing.committedUnits))
            let contract = SupplyContract(id: "C-tour-\(company.id)", buyerCompanyID: company.id, lineID: first.row.id, listingID: first.listing.id,
                                          supplierOwnerID: first.listing.ownerID, supplierName: first.listing.ownerName, unitsPerWeek: units,
                                          startDay: today, unitFactor: first.listing.unitFactor, generosity: .normal)
            let spend: Double = market.marketWeekly(e, companyID: company.id, lineID: first.row.id)
            if store.act({ $0.signPlayerSupplier(contract: contract, listing: first.listing, weeklyMarketSpend: spend) }) == true { signed = true }
        }
        if signed, let e = store.engine { market.service.restore(contracts: e.playerSupplyContracts) }
        for tradeID in ["cafe", "factory"] {
            guard let e = store.engine, let company = e.state.companies.first(where: { $0.type == tradeID && $0.status == .open }) else { continue }
            let today: Int = SupplyMarketStore.today(e)
            let held: Set<String> = Set(e.playerSupplyContracts.filter { $0.buyerCompanyID == company.id }.map { $0.lineID })
            let rows: [SupplyRow] = e.supplyLines(companyID: company.id).flatMap { (g: SupplyGroup) -> [SupplyRow] in g.rows }
            let ordered: [SupplyRow] = rows.filter { !held.contains($0.id) } + rows.filter { held.contains($0.id) }
            var sent = false
            for row in ordered where !sent {
                let current: String? = market.service.contract(buyerCompanyID: company.id, lineID: row.id)?.listingID
                for l in market.service.listings(lineID: row.id).reversed() where !sent && l.id != current && !l.stopped && !l.paused && l.stopsDay == nil
                    && e.playerSupplyAllowed(companyID: company.id, listing: l) && e.playerSupplyFit(companyID: company.id, listing: l, today: today) != .cannot {
                    let result: SettingResult? = store.act { $0.sendSupplyOffer(id: "O-tour-\(company.id)", companyID: company.id, listing: l, generosity: .normal) }
                    if case .applied? = result { sent = true }
                }
            }
        }
    }

    @MainActor private static func seedDesk(_ store: GameStore) {
        guard let e = store.engine, let factory = e.state.companies.first(where: { $0.type == "factory" && $0.status == .open }),
              let product = e.salesDesk(companyID: factory.id)?.products.first else { return }
        _ = store.act { $0.setDeskPrice(companyID: factory.id, product: product.id, price: product.referencePrice) }
        let orders: [(bot: Bot, quantity: Int, generosity: SupplyGenerosity)] = [(bots[1], 12, .normal), (bots[4], 30, .generous), (bots[5], 8, .lean), (bots[6], 15, .normal)]
        var firstID: String?
        for o in orders {
            let request = DeskIncoming(id: "tour-order-\(o.bot.id)", kind: .supply, buyerKey: o.bot.id, buyerName: o.bot.name, buyerIsPlayer: true, product: product.id,
                                       quantity: o.quantity, price: product.referencePrice, generosity: o.generosity)
            let made: String? = store.act { $0.receiveDeskRequest(companyID: factory.id, request: request) } ?? nil
            if firstID == nil { firstID = made }
        }
        if let firstID { _ = store.act { $0.acceptDeskRequest(companyID: factory.id, requestID: firstID) } }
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
