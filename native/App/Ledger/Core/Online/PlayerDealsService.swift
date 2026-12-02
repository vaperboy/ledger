import Foundation
import GameCore
import Countries
import Businesses
import Events
import Simulation

enum PlayerDealsEvent: Equatable {
    case applicant(companyID: Int, PlayerDeals.PlayerApplicant)
    case buyerOffer(companyID: Int, buyer: CompanySale.PlayerBuyer, price: Double)
    case serverApplicant(token: String, companyID: Int, PlayerDeals.PlayerApplicant)
    case franchiseAnswer(token: String, brandID: String, answer: PlayerDeals.FranchiseAnswer)
    case serverOffer(token: String, companyID: Int, buyer: CompanySale.PlayerBuyer, price: Double, currency: String)
    case companyOfferEnded(token: String, company: String)
    case companySold(token: String, companyID: Int)
}

protocol PlayerDealsService: AnyObject {
    var onChange: (() -> Void)? { get set }
    var buyerLinkKeys: Set<String> { get }

    func franchiseOffers(today: Int) -> [PlayerDeals.FranchiseListing]
    func companyOffers(today: Int) -> [PlayerDeals.CompanyListing]
    func makeOffer(listingID: String, price: Double, round: Int, today: Int) -> PlayerDeals.Reply
    func soldToPlayer(listingID: String)

    func publish(franchise: PlayerDeals.FranchiseListing)
    func withdrawFranchise(companyID: Int)
    func publish(company: PlayerDeals.CompanyListing)
    func withdrawCompany(companyID: Int)

    func advance(today: Int) -> [PlayerDealsEvent]

    var companySalesOpen: Bool { get }
    func useSave(_ id: String)
    func refresh()
    func apply(franchise: PlayerDeals.FranchiseListing, applicant: PlayerDeals.PlayerApplicant) async throws
    func answer(applicant profileCode: String, companyID: Int, accepted: Bool)
    func taken(_ token: String)

    var offersAnsweredLater: Bool { get }
    var offeredListings: Set<String> { get }
    func publish(company: PlayerDeals.CompanyListing, currency: String, rate: Double, today: Int)
    func sendOffer(listingID: String, price: Double, cash: Double) async throws
    func answer(offerID: String, accepted: Bool) async throws -> String
    func reportCash(_ cash: Double, rate: Double)
    func reverse(offerID: String) async throws
}

extension PlayerDealsService {
    var companySalesOpen: Bool { true }
    func useSave(_ id: String) {}
    func refresh() {}
    func apply(franchise: PlayerDeals.FranchiseListing, applicant: PlayerDeals.PlayerApplicant) async throws {}
    func answer(applicant profileCode: String, companyID: Int, accepted: Bool) {}
    func taken(_ token: String) {}
    var offersAnsweredLater: Bool { false }
    var offeredListings: Set<String> { [] }
    func publish(company: PlayerDeals.CompanyListing, currency: String, rate: Double, today: Int) { publish(company: company) }
    func sendOffer(listingID: String, price: Double, cash: Double) async throws {}
    func answer(offerID: String, accepted: Bool) async throws -> String { "" }
    func reportCash(_ cash: Double, rate: Double) {}
    func reverse(offerID: String) async throws {}
}

@MainActor final class PlayerDealsStore: ObservableObject {
    static let shared = PlayerDealsStore()

    @Published private(set) var revision = 0
    var service: PlayerDealsService {
        didSet { service.onChange = { [weak self] in self?.touch() }; touch() }
    }

    nonisolated static func makeService() -> PlayerDealsService {
        if let server = OnlineBackend.shared as? SupabaseOnlineService { return SupabasePlayerDealsService(online: server) }
        return MockPlayerDealsService()
    }

    nonisolated static func makeOrderService() -> OrderRequestsService {
        if let server = OnlineBackend.shared as? SupabaseOnlineService { return SupabaseOrderRequestsService(online: server) }
        return MockOrderRequestsService()
    }

    var orders: OrderRequestsService

    private var orderSyncRunning = false
    private var fedRequests: Set<String> = []
    private var toldAnswers: Set<String> = []

    init(service: PlayerDealsService = PlayerDealsStore.makeService(), orders: OrderRequestsService = PlayerDealsStore.makeOrderService()) {
        self.service = service
        self.orders = orders
        service.onChange = { [weak self] in self?.touch() }
    }

    private func touch() { DispatchQueue.main.async { [weak self] in self?.revision += 1 } }

    private struct Me { var id = "me"; var name: String; var code = "YOU"; var link = "me" }

    func sync(_ store: GameStore) {
        guard let e = store.engine else { return }
        let me = Me(name: e.state.player.name)
        let today: Int = PlayerDeals.today(e.state)
        let home: Currency = e.homeCurrency
        service.useSave(GameStore.saveID(e.state))
        service.reportCash(e.liquidCash, rate: home.rate)
        service.refresh()
        for co in e.state.companies {
            if co.status.isLive, let l = e.franchiseListing(companyID: co.id, ownerID: me.id, ownerName: me.name, profileCode: me.code, linkKey: me.link) {
                service.publish(franchise: l)
            } else {
                service.withdrawFranchise(companyID: co.id)
            }
            if co.status.isLive, co.ownership >= 100, e.playerSaleUntil(companyID: co.id) != nil,
               let l = e.companyListing(companyID: co.id, ownerID: me.id, ownerName: me.name, profileCode: me.code, linkKey: me.link, askPrice: Self.asking(e, co.id)) {
                service.publish(company: l, currency: home.country.currencyCode, rate: home.rate, today: today)
            } else {
                service.withdrawCompany(companyID: co.id)
            }
        }
        syncOrderRequests(store)
        for ev in service.advance(today: today) {
            switch ev {
            case .applicant(let id, let a):
                _ = book(store, e, companyID: id, applicant: a)
            case .serverApplicant(let token, let id, var a):
                if let co = e.state.company(id) { a.capital = e.currency(for: co).scaledPrice(a.capital) }
                if book(store, e, companyID: id, applicant: a) { service.taken(token) }
            case .buyerOffer(let id, let b, let price):
                _ = store.act { $0.addPlayerSaleOffer(companyID: id, buyer: b, price: price) }
            case .serverOffer(let token, let id, let b, let price, let currency):
                let game: Double = price * e.settlementRate(currency)
                if store.act({ $0.addPlayerSaleOffer(companyID: id, buyer: b, price: game) }) == true { service.taken(token) }
            case .companyOfferEnded(let token, let name):
                store.tell("Offer not taken", "Your offer for \(name) was not taken.", tone: "n")
                service.taken(token)
            case .companySold(let token, let id):
                _ = store.act { $0.releaseSoldCompany(companyID: id) }
                service.taken(token)
            case .franchiseAnswer(let token, let brandID, let answer):
                if store.act({ $0.answerPlayerFranchiseApplication(brandID: brandID, answer: answer) }) == true { service.taken(token) }
            }
        }
    }

    func sendOrderRequest(_ draft: OrderRequestDraft) async throws { try await orders.send(draft) }

    private func syncOrderRequests(_ store: GameStore) {
        guard !orderSyncRunning else { return }
        orderSyncRunning = true
        let service: OrderRequestsService = orders
        Task { [weak self, weak store] in
            guard let self else { return }
            defer { self.orderSyncRunning = false }
            guard let store else { return }
            if let inbox = try? await service.inbox() { await self.take(inbox, store, service) }
            await self.deliverDecisions(store, service)
        }
    }

    private func take(_ inbox: OrderRequestInbox, _ store: GameStore, _ service: OrderRequestsService) async {
        var acked: [String] = []
        var declined: [String] = []
        for r in inbox.incoming {
            if !fedRequests.contains(r.id) {
                let companyID: Int? = OnlineSettlements.companyID(fromKey: r.companyKey)
                guard let fed = store.act({ (e: inout GameEngine) -> Bool in
                    guard let companyID else { return false }
                    if r.kind == "account" { return e.receiveKeyAccountRequest(companyID: companyID, request: KeyAccounts.Request(id: r.id, name: r.name, share: r.share, tradeID: r.trade)) }
                    return e.receiveOrderRequest(companyID: companyID, request: SalesChannel.OrderRequest(id: r.id, customer: r.name, units: r.units, discount: r.discount, weeks: r.weeks,
                                                                                                           paymentWeeks: r.payWeeks, reliability: r.reliability, buyerIsPlayer: !r.fromBot))
                }) else { continue }
                fedRequests.insert(r.id)
                if !fed { declined.append(r.id) }
            }
            acked.append(r.id)
        }
        for id in declined { _ = try? await service.answer(requestID: id, accepted: false) }
        var seen: [String] = []
        for a in inbox.answers {
            if !toldAnswers.contains(a.id) {
                toldAnswers.insert(a.id)
                store.tell("Order request", a.status == "accepted" ? "\(a.name) accepted your order request." : "\(a.name) declined your order request.", tone: a.status == "accepted" ? "good" : "n")
            }
            seen.append(a.id)
        }
        if !acked.isEmpty || !seen.isEmpty { _ = try? await service.acknowledge(incoming: acked, answers: seen) }
    }

    private func deliverDecisions(_ store: GameStore, _ service: OrderRequestsService) async {
        guard let e = store.engine else { return }
        var done: [String] = []
        for d in e.orderRequestDecisions {
            do {
                try await service.answer(requestID: d.id, accepted: d.accepted)
                done.append(d.id)
            } catch {
                let known: OnlineError? = error as? OnlineError
                if known == .offline || known == .notSignedIn || known == .timedOut || known == .busy { break }
                done.append(d.id)
            }
        }
        if !done.isEmpty { _ = store.act { $0.clearOrderRequestDecisions(ids: done) } }
    }

    private func book(_ store: GameStore, _ e: GameEngine, companyID id: Int, applicant: PlayerDeals.PlayerApplicant) -> Bool {
        var a: PlayerDeals.PlayerApplicant = applicant
        if a.cityID.isEmpty, let co = e.state.company(id) {
            let cities = e.data.countries.resolve(co.countryCode, orHome: e.state.homeCountryCode).cities
            if !cities.isEmpty { a.cityID = cities[(Int(a.profileCode.dropFirst()) ?? 0) % cities.count].id }
        }
        let placed: Bool? = store.act { $0.addFranchiseApplicant(companyID: id, applicant: a) }
        return placed == true
    }

    static func asking(_ e: GameEngine, _ companyID: Int) -> Double {
        max(1000, (e.companyAskingValue(companyID: companyID) * 1.15 / 1000).rounded() * 1000)
    }

    func franchiseOffers(_ e: GameEngine) -> [PlayerDeals.FranchiseListing] {
        let today: Int = PlayerDeals.today(e.state)
        return service.franchiseOffers(today: today).filter { $0.applicationsOpen && FranchiseBrands.isFranchisable($0.tradeID) }
            .map { (l: PlayerDeals.FranchiseListing) -> PlayerDeals.FranchiseListing in
                var x = l
                if x.countryCode.isEmpty { x.countryCode = e.state.homeCountryCode }
                return x
            }
            .sorted { $0.strength != $1.strength ? $0.strength > $1.strength : $0.id < $1.id }
    }

    func sendOffer(_ e: GameEngine, listing l: PlayerDeals.CompanyListing, price: Double) async throws {
        let rate: Double = max(0.0001, e.settlementRate(l.currencyCode))
        try await service.sendOffer(listingID: l.id, price: price / rate, cash: e.liquidCash / rate)
    }

    func companyOffers(_ e: GameEngine) -> [PlayerDeals.CompanyListing] {
        let today: Int = PlayerDeals.today(e.state)
        return service.companyOffers(today: today).filter { $0.isOpen(today: today) && e.data.catalog[$0.tradeID] != nil }.map { (l: PlayerDeals.CompanyListing) -> PlayerDeals.CompanyListing in
            var x = l.fromServer ? PlayerDeals.scaled(l, by: e.settlementRate(l.currencyCode)) : l
            if x.countryCode.isEmpty { x.countryCode = e.state.homeCountryCode }
            if x.cityID.isEmpty { x.cityID = e.state.player.cityID }
            return x
        }.sorted { $0.askPrice != $1.askPrice ? $0.askPrice < $1.askPrice : $0.id < $1.id }
    }
}
