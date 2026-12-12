import Foundation
import GameCore
import Countries
import Businesses
import Events
import Simulation

enum PlayerDealsEvent: Equatable {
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

    func publish(franchise: PlayerDeals.FranchiseListing)
    func withdrawFranchise(companyID: Int)
    func publish(company: PlayerDeals.CompanyListing)
    func withdrawCompany(companyID: Int)

    func advance(today: Int) -> [PlayerDealsEvent]

    func useSave(_ id: String)
    func refresh()
    func apply(franchise: PlayerDeals.FranchiseListing, applicant: PlayerDeals.PlayerApplicant) async throws
    func answer(applicant profileCode: String, companyID: Int, accepted: Bool)
    func taken(_ token: String)

    var offersAnsweredLater: Bool { get }
    var offeredListings: Set<String> { get }
    func publish(company: PlayerDeals.CompanyListing, currency: String, rate: Double, today: Int)
    func sendOffer(listingID: String, price: Double, cash: Double) async throws -> String
    func answer(offerID: String, accepted: Bool) async throws -> String
    func reportCash(_ cash: Double, rate: Double)
    func reverse(offerID: String) async throws
}

extension PlayerDealsService {
    func useSave(_ id: String) {}
    func refresh() {}
    func apply(franchise: PlayerDeals.FranchiseListing, applicant: PlayerDeals.PlayerApplicant) async throws {}
    func answer(applicant profileCode: String, companyID: Int, accepted: Bool) {}
    func taken(_ token: String) {}
    var offersAnsweredLater: Bool { false }
    var offeredListings: Set<String> { [] }
    func publish(company: PlayerDeals.CompanyListing, currency: String, rate: Double, today: Int) { publish(company: company) }
    func sendOffer(listingID: String, price: Double, cash: Double) async throws -> String { "" }
    func answer(offerID: String, accepted: Bool) async throws -> String { "" }
    func reportCash(_ cash: Double, rate: Double) {}
    func reverse(offerID: String) async throws {}
}

final class OfflinePlayerDealsService: PlayerDealsService {
    var onChange: (() -> Void)?
    let buyerLinkKeys: Set<String> = ["me"]

    func franchiseOffers(today: Int) -> [PlayerDeals.FranchiseListing] { [] }
    func companyOffers(today: Int) -> [PlayerDeals.CompanyListing] { [] }
    func publish(franchise: PlayerDeals.FranchiseListing) {}
    func withdrawFranchise(companyID: Int) {}
    func publish(company: PlayerDeals.CompanyListing) {}
    func withdrawCompany(companyID: Int) {}
    func advance(today: Int) -> [PlayerDealsEvent] { [] }
}

@MainActor final class PlayerDealsStore: ObservableObject {
    static let shared = PlayerDealsStore()

    @Published private(set) var revision = 0
    var service: PlayerDealsService {
        didSet { service.onChange = { [weak self] in self?.touch() }; touch() }
    }

    nonisolated static func makeService() -> PlayerDealsService {
        if TourWorld.enabled { return TourPlayerDealsService() }
        if let server = OnlineBackend.shared as? SupabaseOnlineService { return SupabasePlayerDealsService(online: server) }
        return OfflinePlayerDealsService()
    }

    init(service: PlayerDealsService = PlayerDealsStore.makeService()) {
        self.service = service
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
            let stake: Bool = (e.saleListing(companyID: co.id)?.pct ?? 100) < 100
            if co.status.isLive, co.ownership >= 100 || stake, e.playerSaleUntil(companyID: co.id) != nil,
               let l = e.companyListing(companyID: co.id, ownerID: me.id, ownerName: me.name, profileCode: me.code, linkKey: me.link, askPrice: Self.asking(e, co.id)) {
                service.publish(company: l, currency: home.country.currencyCode, rate: home.rate, today: today)
            } else {
                service.withdrawCompany(companyID: co.id)
            }
        }
        for ev in service.advance(today: today) {
            switch ev {
            case .serverApplicant(let token, let id, var a):
                if let co = e.state.company(id) { a.capital = e.currency(for: co).scaledPrice(a.capital) }
                if book(store, e, companyID: id, applicant: a) { service.taken(token) }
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

    func sendOffer(_ e: GameEngine, listing l: PlayerDeals.CompanyListing, price: Double) async throws -> String {
        let rate: Double = max(0.0001, e.settlementRate(l.currencyCode))
        return try await service.sendOffer(listingID: l.id, price: price / rate, cash: e.liquidCash / rate)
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
