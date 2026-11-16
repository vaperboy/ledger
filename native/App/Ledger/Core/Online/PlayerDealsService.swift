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
    /// From the server: a real player offered for this company. The price is in `currency`, not in game money. The game confirms with `taken(_:)`.
    case serverOffer(token: String, companyID: Int, buyer: CompanySale.PlayerBuyer, price: Double, currency: String)
    /// From the server: the seller did not take this player's offer, or it ran out. The game confirms with `taken(_:)`.
    case companyOfferEnded(token: String, company: String)
    /// From the server: this company was sold to another player. The game confirms with `taken(_:)`.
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

    /// True when a company offer is answered later by the seller, so the offer sheet sends it instead of bargaining at once.
    var offersAnsweredLater: Bool { get }
    /// The companies this player has an offer waiting on.
    var offeredListings: Set<String> { get }
    /// Lists a company for sale; `rate` is game money per unit of `currency`, and `today` is the game's day, which the listing's last day is measured from.
    func publish(company: PlayerDeals.CompanyListing, currency: String, rate: Double, today: Int)
    /// Sends an offer, in the listing's currency, for a company another player lists; throws when the server refuses it.
    /// `cash` is what the buyer holds, in the same currency as the price.
    func sendOffer(listingID: String, price: Double, cash: Double) async throws
    /// The seller's answer to an offer that came through the server; accepting makes the server book the sale. Returns the server's verdict: accepted, declined or buyer_short.
    func answer(offerID: String, accepted: Bool) async throws -> String
    /// Tells the server how much cash this player holds (game money and the rate to the server's currency), so offers are judged against it.
    func reportCash(_ cash: Double, rate: Double)
    /// Asks the server to undo a purchase the game could not book.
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
            // Only a company that is wholly the player's can be sold to another player.
            if co.status.isLive, co.ownership >= 100, e.playerSaleUntil(companyID: co.id) != nil,
               let l = e.companyListing(companyID: co.id, ownerID: me.id, ownerName: me.name, profileCode: me.code, linkKey: me.link, askPrice: Self.asking(e, co.id)) {
                service.publish(company: l, currency: home.country.currencyCode, rate: home.rate, today: today)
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
            case .serverOffer(let token, let id, let b, let price, let currency):
                // The price arrives in the listing's currency; the seller reads and books it in game money.
                let game: Double = price * e.settlementRate(currency)
                if store.act({ $0.addPlayerSaleOffer(companyID: id, buyer: b, price: game) }) == true { service.taken(token) }
            case .companyOfferEnded(let token, let name):
                store.tell("Offer not taken", "Your offer for \(name) was not taken.", tone: "n")
                service.taken(token)
            case .companySold(let token, let id):
                _ = store.act { $0.releaseSoldCompany(companyID: id) }
                service.taken(token)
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

    /// Sends an offer for a company another player lists; the price is in game money and goes out in the listing's currency.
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
