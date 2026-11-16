import Foundation
import GameCore
import Countries
import Businesses
import Events
import Simulation

enum PlayerDealsEvent: Equatable {
    case applicant(companyID: Int, PlayerDeals.PlayerApplicant)
    case buyerOffer(companyID: Int, buyer: CompanySale.PlayerBuyer, price: Double)
    /// From the server: a real player applied to this company's franchise. Money figures are in base units. The game confirms with `taken(_:)`.
    case serverApplicant(token: String, companyID: Int, PlayerDeals.PlayerApplicant)
    /// From the server: the franchisor's answer to an application this player sent. The game confirms with `taken(_:)`.
    case franchiseAnswer(token: String, brandID: String, answer: PlayerDeals.FranchiseAnswer)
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

    /// False when sales of companies between players are not available, so the screens do not offer them.
    var companySalesOpen: Bool { get }
    /// Which saved game is playing, so listings and applications of one game are not mixed with another's.
    func useSave(_ id: String)
    /// Reads the server in the background; the screens refresh through `onChange`.
    func refresh()
    /// Sends this player's application for a unit of another player's franchise; throws when the server refuses it.
    func apply(franchise: PlayerDeals.FranchiseListing, applicant: PlayerDeals.PlayerApplicant) async throws
    /// The franchisor's decision about the player who applied with this profile code.
    func answer(applicant profileCode: String, companyID: Int, accepted: Bool)
    /// The game has booked a server event, so the server need not send it again.
    func taken(_ token: String)
}

extension PlayerDealsService {
    var companySalesOpen: Bool { true }
    func useSave(_ id: String) {}
    func refresh() {}
    func apply(franchise: PlayerDeals.FranchiseListing, applicant: PlayerDeals.PlayerApplicant) async throws {}
    func answer(applicant profileCode: String, companyID: Int, accepted: Bool) {}
    func taken(_ token: String) {}
}

@MainActor final class PlayerDealsStore: ObservableObject {
    static let shared = PlayerDealsStore()

    @Published private(set) var revision = 0
    var service: PlayerDealsService {
        didSet { service.onChange = { [weak self] in self?.touch() }; touch() }
    }

    // With a game server, offers come from real players; the device market is only for playing offline.
    nonisolated static func makeService() -> PlayerDealsService {
        if let server = OnlineBackend.shared as? SupabaseOnlineService { return SupabasePlayerDealsService(online: server) }
        return MockPlayerDealsService()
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
        service.useSave(GameStore.saveID(e.state))
        service.refresh()
        for co in e.state.companies {
            if co.status.isLive, let l = e.franchiseListing(companyID: co.id, ownerID: me.id, ownerName: me.name, profileCode: me.code, linkKey: me.link) {
                service.publish(franchise: l)
            } else {
                service.withdrawFranchise(companyID: co.id)
            }
            if co.status.isLive, e.playerSaleUntil(companyID: co.id) != nil,
               let l = e.companyListing(companyID: co.id, ownerID: me.id, ownerName: me.name, profileCode: me.code, linkKey: me.link, askPrice: Self.asking(e, co.id)) {
                service.publish(company: l)
            } else {
                service.withdrawCompany(companyID: co.id)
            }
        }
        for ev in service.advance(today: today) {
            switch ev {
            case .applicant(let id, let a):
                _ = book(store, e, companyID: id, applicant: a)
            case .serverApplicant(let token, let id, var a):
                // Their capital arrives in base units; the franchisor reads it in the company's own currency.
                if let co = e.state.company(id) { a.capital = e.currency(for: co).scaledPrice(a.capital) }
                if book(store, e, companyID: id, applicant: a) { service.taken(token) }
            case .buyerOffer(let id, let b, let price):
                _ = store.act { $0.addPlayerSaleOffer(companyID: id, buyer: b, price: price) }
            case .franchiseAnswer(let token, let brandID, let answer):
                // An answer to an application made in another saved game stays on the server until that game is played.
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

    func companyOffers(_ e: GameEngine) -> [PlayerDeals.CompanyListing] {
        let today: Int = PlayerDeals.today(e.state)
        return service.companyOffers(today: today).filter { $0.isOpen(today: today) && e.data.catalog[$0.tradeID] != nil }.map { (l: PlayerDeals.CompanyListing) -> PlayerDeals.CompanyListing in
            var x = l
            if x.countryCode.isEmpty { x.countryCode = e.state.homeCountryCode }
            if x.cityID.isEmpty { x.cityID = e.state.player.cityID }
            return x
        }.sorted { $0.askPrice != $1.askPrice ? $0.askPrice < $1.askPrice : $0.id < $1.id }
    }
}
