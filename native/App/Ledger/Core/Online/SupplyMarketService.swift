import Foundation
import SwiftUI
import Businesses
import Events
import Simulation

struct SupplyMarketPlayer: Equatable {
    var ownerID: String
    var ownerName: String
    var profileCode: String
    var companyName: String
    var tradeID: String
    var city: String
    var region: String
    var linkKey: String
    var isFriend: Bool
    var country: String = ""
}

protocol SupplyMarketPlayers {
    func players() -> [SupplyMarketPlayer]
}

enum SupplyMarketPlayersSource {
    nonisolated(unsafe) static var provider: SupplyMarketPlayers?
}

struct SupplyOfferDraft: Equatable {
    var buyerCompanyID: Int
    var lineID: String
    var listingID: String
    var units: Int
    var unitFactor: Double
    var weeks: Int
}

enum SupplyOfferOutcome: Equatable {
    case sent(thread: String?)
    case refused(String)
}

struct SupplyWantDraft: Equatable {
    var buyerCompanyID: Int
    var lineID: String
    var units: Int
    var unitFactor: Double
    var weeks: Int
}

struct SupplyOfferAnswer: Equatable {
    enum Kind: Equatable {
        case accepted(SupplyContract?)
        case declined
        case expired
        case countered(SupplyOffers.Counter)
    }

    var offerID: String
    var kind: Kind
}

enum SupplyMarketEvent: Equatable {
    case shortDelivery(listingID: String)
    case delivery(listingID: String, promised: Int, delivered: Int, orders: Int, late: Int)
    case supplierEnded(SupplyFallback)
    case answered(SupplyOfferAnswer)
}

struct SupplierProfile: Equatable {
    var ownerID: String
    var ownerName: String
    var profileCode: String
    var isFriend: Bool
    var listings: [SupplyListing]
}

protocol SupplyMarketService: AnyObject {
    var onChange: (() -> Void)? { get set }

    func listings(lineID: String) -> [SupplyListing]
    func listing(_ id: String) -> SupplyListing?
    func profile(ownerID: String) -> SupplierProfile?
    func knownSuppliers() -> Set<String>
    func setKnown(ownerID: String, _ known: Bool)
    func contract(buyerCompanyID: Int, lineID: String) -> SupplyContract?
    func endContract(buyerCompanyID: Int, lineID: String)
    var buyerLinkKeys: Set<String> { get }

    var ownerID: String { get }
    func restore(contracts: [SupplyContract])
    func openContractsAsSupplier(ownerID: String) -> Int

    func marketPrice(currency: String) -> Double?
    func sendOffer(_ draft: SupplyOfferDraft, today: Int) async throws -> String
    func answerCounter(offerID: String, accept: Bool) async throws -> Bool
    func postWant(_ draft: SupplyWantDraft, currency: String) async throws
    func withdrawWant(buyerCompanyID: Int, lineID: String) async throws

    func advance(today: Int) -> [SupplyMarketEvent]
    func supplierStopped(ownerID: String, reason: SupplyEnd) -> [SupplyFallback]
}

@MainActor final class SupplyMarketStore: ObservableObject {
    static let shared = SupplyMarketStore()

    @Published private(set) var revision = 0
    var service: SupplyMarketService {
        didSet { service.onChange = { [weak self] in self?.touch() }; hydratedFor = nil; touch() }
    }
    private var hydratedFor: Int?

    static func makeService() -> SupplyMarketService {
        if let server = OnlineBackend.shared as? SupabaseOnlineService { return SupabaseSupplyMarketService(online: server) }
        return MockSupplyMarketService()
    }

    init(service: SupplyMarketService? = nil) {
        let service = service ?? SupplyMarketStore.makeService()
        self.service = service
        service.onChange = { [weak self] in self?.touch() }
    }

    private func touch() {
        DispatchQueue.main.async { [weak self] in self?.revision += 1 }
    }

    static func today(_ e: GameEngine) -> Int { e.state.week * 7 + e.state.day }

    private func hydrate(_ e: GameEngine) {
        guard hydratedFor != e.state.seed else { return }
        hydratedFor = e.state.seed
        service.restore(contracts: e.playerSupplyContracts)
    }

    func sync(_ store: GameStore) {
        guard let e = store.engine else { return }
        hydrate(e)
        if let server = service as? SupabaseSupplyMarketService {
            server.keep(only: Set(e.playerSupplyContracts.map { (c: SupplyContract) -> String in c.id }))
            server.follow(offers: e.ownSupplyOffers, currencies: e.supplyCurrencies)
            for c in server.newContracts(today: Self.today(e)) { book(store, contract: c) }
        }
        let today: Int = Self.today(e)
        for ev in service.advance(today: today) {
            switch ev {
            case .delivery(let listingID, let promised, let delivered, let orders, let late):
                _ = store.act { $0.reportSupplyDelivery(listingID: listingID, promised: promised, delivered: delivered, orders: orders, late: late) }
            case .shortDelivery(let listingID):
                _ = store.act { $0.reportShortDelivery(listingID: listingID) }
            case .supplierEnded(let f):
                fallBack(store, f)
            case .answered(let a):
                record(store, a)
            }
        }
    }

    func accountDeleted(_ store: GameStore) {
        for f in service.supplierStopped(ownerID: service.ownerID, reason: .accountDeleted) { fallBack(store, f) }
    }

    func marketWeekly(_ e: GameEngine, companyID: Int, lineID: String) -> Double {
        let row: SupplyRow? = e.supplyLines(companyID: companyID).flatMap { (g: SupplyGroup) -> [SupplyRow] in g.rows }.first { (r: SupplyRow) -> Bool in r.id == lineID }
        return row?.offers.first(where: { (o: SupplyOfferRow) -> Bool in o.isNone })?.weekly ?? row?.weekly ?? 0
    }

    func sendOffer(_ store: GameStore, _ draft: SupplyOfferDraft) async -> SupplyOfferOutcome {
        guard let e = store.engine, let listing = service.listing(draft.listingID) else { return .refused("That supplier is gone.") }
        hydrate(e)
        do {
            let id: String = try await service.sendOffer(draft, today: Self.today(e))
            let r: SettingResult? = store.act { $0.sendSupplyOffer(id: id, companyID: draft.buyerCompanyID, listing: listing, units: draft.units, unitFactor: draft.unitFactor, weeks: draft.weeks) }
            if case .refused(let why)? = r { return .refused(why) }
            touch()
            return .sent(thread: UUID(uuidString: id) != nil ? id : nil)
        } catch {
            return .refused(error.localizedDescription)
        }
    }

    func answerCounter(_ store: GameStore, offer: SupplyOffers.Offer, accept: Bool) async -> String? {
        do {
            let signed: Bool = try await service.answerCounter(offerID: offer.id, accept: accept)
            if !accept || !signed {
                _ = store.act { $0.declineSupplyCounter(id: offer.id) }
                touch()
                return accept ? "They can no longer supply that." : nil
            }
            _ = store.act { $0.acceptSupplyCounter(id: offer.id) }
            sync(store)
            return nil
        } catch {
            return error.localizedDescription
        }
    }

    func postWant(_ store: GameStore, _ draft: SupplyWantDraft, currency: String) async -> String? {
        guard store.engine != nil else { return "There is no game open." }
        let id: String = UUID().uuidString
        let r: SettingResult? = store.act { $0.postSupplyWant(id: id, companyID: draft.buyerCompanyID, lineID: draft.lineID, units: draft.units, weeks: draft.weeks) }
        if case .refused(let why)? = r { return why }
        do {
            try await service.postWant(draft, currency: currency)
            touch()
            return nil
        } catch {
            if let w = store.engine?.supplyWants(companyID: draft.buyerCompanyID).first(where: { (x: SupplyOffers.Want) -> Bool in x.id == id }) {
                _ = store.act { $0.withdrawSupplyWant(id: w.id) }
            }
            return error.localizedDescription
        }
    }

    func withdrawWant(_ store: GameStore, want: SupplyOffers.Want) async {
        _ = store.act { $0.withdrawSupplyWant(id: want.id) }
        try? await service.withdrawWant(buyerCompanyID: want.buyerID, lineID: want.lineID)
        touch()
    }

    func record(_ store: GameStore, _ a: SupplyOfferAnswer) {
        guard let e = store.engine, let offer = SupplyOffers.offers(e.state).first(where: { (o: SupplyOffers.Offer) -> Bool in o.id == a.offerID }) else { return }
        switch a.kind {
        case .declined where offer.isOpen:
            _ = store.act { $0.recordSupplyAnswer(id: offer.id, status: .declined) }
            store.tell("Offer turned down", "\(offer.supplierName) turned down your offer.", tone: "n")
        case .expired where offer.isOpen:
            _ = store.act { $0.recordSupplyAnswer(id: offer.id, status: .expired) }
        case .countered(let c) where offer.status == .sent:
            _ = store.act { $0.recordSupplyAnswer(id: offer.id, status: .countered, counter: c) }
            store.tell("Counter offer", "\(offer.supplierName) answered with a different price.", tone: "n")
        case .accepted(let contract):
            if offer.isOpen { _ = store.act { $0.recordSupplyAnswer(id: offer.id, status: .accepted) } }
            if let contract { book(store, contract: contract) }
        default:
            break
        }
        touch()
    }

    private func book(_ store: GameStore, contract c: SupplyContract) {
        guard let e = store.engine, let listing = service.listing(c.listingID), e.state.company(c.buyerCompanyID) != nil else { return }
        let spend: Double = marketWeekly(e, companyID: c.buyerCompanyID, lineID: c.lineID)
        let accepted: SupplyOffers.Offer? = e.supplyOffers(companyID: c.buyerCompanyID).first { (o: SupplyOffers.Offer) -> Bool in
            o.status == .accepted && o.lineID == c.lineID && o.listingID == c.listingID
        }
        let booked: Bool
        if let accepted {
            booked = store.act { $0.signAcceptedSupplyOffer(offerID: accepted.id, contractID: c.id, listing: listing, startDay: c.startDay, weeklyMarketSpend: spend) } ?? false
        } else {
            booked = store.act { $0.signPlayerSupplier(contract: c, listing: listing, weeklyMarketSpend: spend) } ?? false
        }
        guard booked else {
            service.endContract(buyerCompanyID: c.buyerCompanyID, lineID: c.lineID)
            return
        }
        let who: String = listing.companyName.isEmpty ? listing.ownerName : listing.companyName
        store.tell("Supplier signed", "\(who) now supplies \(listing.lineName.lowercased()).", tone: "good")
    }

    func end(_ store: GameStore, companyID: Int, lineID: String) -> String? {
        let r: SettingResult? = store.act { $0.cancelPlayerSupplier(companyID: companyID, lineID: lineID) }
        if case .refused(let why)? = r { return why }
        service.endContract(buyerCompanyID: companyID, lineID: lineID)
        return nil
    }

    func fallBack(_ store: GameStore, _ f: SupplyFallback) {
        _ = store.act { $0.applySupplierFallback(f) }
        store.tell(f.title, f.body, tone: "bad")
    }
}
