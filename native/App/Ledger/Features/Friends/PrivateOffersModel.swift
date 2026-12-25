import Foundation
import Observation
import GameCore
import Countries
import Businesses
import OnlineLogic
import Simulation

enum OfferMoney {
    static func text(_ amount: Double, _ e: GameEngine) -> String {
        e.homeCurrency.amount(amount)
    }

    static func server(typed: Double, _ e: GameEngine) -> Double {
        (typed * e.homeCurrency.rate * 100).rounded() / 100
    }
}

enum OfferAction: String {
    case accept, decline, counter, withdraw
    case acceptCounter = "accept_counter"
    case declineCounter = "decline_counter"
}

@MainActor @Observable final class PrivateOffersModel {
    static let shared = PrivateOffersModel()

    private(set) var offers: [PrivateOffer] = []
    private(set) var busy: Set<String> = []
    @ObservationIgnored private var tried: Set<String> = []
    @ObservationIgnored private var owner: String?
    @ObservationIgnored private var missing = false

    var waiting: Int { offers.filter { (o: PrivateOffer) -> Bool in (o.selling && o.status == "open") || (!o.selling && o.status == "countered") }.count }

    func refresh(_ online: OnlineSession, store: GameStore) async {
        if owner != online.accountID {
            owner = online.accountID
            offers = []
            tried = []
        }
        guard !missing, online.isSignedIn, let server = online.service as? SupabaseOnlineService else { return }
        do {
            offers = try await server.privateOffers()
        } catch OnlineError.notFound, OnlineError.notAvailable {
            missing = true
            return
        } catch {
            return
        }
        await completeAgreed(online, store: store)
    }

    private func completeAgreed(_ online: OnlineSession, store: GameStore) async {
        for offer in offers where offer.selling && offer.status == "agreed" && !tried.contains(offer.id) && !busy.contains(offer.id) {
            guard sale(offer, store: store) != nil else { continue }
            tried.insert(offer.id)
            _ = await answer(offer, .accept, online: online, store: store)
        }
    }

    func make(kind: String, seller: String, target: String, amount: Double, online: OnlineSession, store: GameStore) async -> String? {
        await online.shareProgress(from: store.engine)
        let spec = WriteSpec(op: "make_private_offer",
                             args: ["kind": .string(kind), "seller": .string(seller), "target": .string(target), "amount": .number(amount)],
                             label: "Send offer", scope: "offer:\(seller):\(target)", overlay: nil, expect: nil)
        return await send(spec, online: online, store: store)
    }

    func answer(_ offer: PrivateOffer, _ action: OfferAction, counter: Double? = nil, online: OnlineSession, store: GameStore) async -> String? {
        var args: [String: JSONScalar] = ["offer": .string(offer.id), "action": .string(action.rawValue)]
        if let counter { args["counter"] = .number(counter) }
        if action == .accept && offer.kind == "company" {
            await online.shareProgress(from: store.engine)
            if let why = problem(offer, store: store) { return why }
            guard let payload = sale(offer, store: store) else { return "That company cannot be sold now." }
            args["sale"] = .string(payload)
        }
        if action == .acceptCounter || action == .counter { await online.shareProgress(from: store.engine) }
        busy.insert(offer.id)
        defer { busy.remove(offer.id) }
        let spec = WriteSpec(op: "answer_private_offer", args: args, label: "Answer offer", scope: "offer:\(offer.id)", overlay: nil, expect: nil)
        return await send(spec, online: online, store: store)
    }

    private func send(_ spec: WriteSpec, online: OnlineSession, store: GameStore) async -> String? {
        switch await OnlineActions.shared.perform(spec) {
        case .done:
            await online.syncWorld(store: store)
            await online.shareProgress(from: store.engine)
            await refresh(online, store: store)
            return nil
        case .rolledBack(let voice):
            return voice.text
        case .pending:
            return "The server has not answered yet. Check again in a minute."
        }
    }

    private func problem(_ offer: PrivateOffer, store: GameStore) -> String? {
        guard let e = store.engine, let id = OnlineSettlements.companyID(fromKey: offer.target) else { return "That company is gone." }
        return e.directSaleProblem(companyID: id)
    }

    private func sale(_ offer: PrivateOffer, store: GameStore) -> String? {
        guard offer.kind == "company", let e = store.engine, let id = OnlineSettlements.companyID(fromKey: offer.target),
              let draft = e.directSaleDraft(companyID: id),
              let snapshot = Self.object(draft.snapshot), let package = Self.object(draft.package) else { return nil }
        let body: [String: Any] = [
            "company_id": draft.companyID, "package": package,
            "key": draft.companyKey, "name": String(draft.name.prefix(60)), "trade": String(draft.tradeID.prefix(40)),
            "country": draft.countryCode.count == 2 ? draft.countryCode.uppercased() : "", "currency": draft.currency,
            "ownership": draft.ownership, "snapshot": snapshot,
        ]
        guard let data = try? JSONSerialization.data(withJSONObject: body) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    private static func object(_ value: JSONValue) -> Any? {
        guard let data = try? JSONEncoder().encode(value) else { return nil }
        return try? JSONSerialization.jsonObject(with: data)
    }
}
