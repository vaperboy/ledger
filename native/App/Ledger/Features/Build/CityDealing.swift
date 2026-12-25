import Foundation
import GameCore
import Businesses
import Property
import Simulation
import OnlineLogic

enum CityDealOrder: Equatable, Sendable {
    case rent(company: Int, replacing: Bool)
    case buyFor(company: Int)
    case buy

    var company: Int? {
        switch self {
        case .rent(let company, _), .buyFor(let company): return company
        case .buy: return nil
        }
    }
}

enum CityDealOutcome: Equatable, Sendable {
    case done(AssetRef?)
    case refused(String)
}

extension CityKey {
    var townKey: String { "\(countryCode).\(cityID)" }
}

extension CityShared {
    var states: [String: CityTownState] {
        Dictionary(towns.map { (entry: (key: CityKey, value: Town)) -> (String, CityTownState) in
            (entry.key.townKey, CityTownState(holders: entry.value.browse.cityHolders, openBlocks: entry.value.browse.openBlocks, taxPercent: entry.value.browse.taxPercent, demandMille: entry.value.browse.demandMille))
        }, uniquingKeysWith: { first, _ in first })
    }
}

enum CityWords {
    static let unreachable = "The city can't be reached right now. Try again."

    static func refusal(_ result: CityDealResult?) -> String {
        switch result {
        case .notEnoughCash?: return "You do not have enough money for this."
        case .taken?: return "This place has just been taken."
        case .unsuitable?: return "This business cannot use this place."
        default: return "This deal cannot be made right now."
        }
    }

    static func refusal(_ error: Error) -> String {
        guard case OnlineError.rejected(let why) = error else { return error.localizedDescription }
        switch why {
        case _ where why.contains("place_taken"): return "This place has just been taken."
        case _ where why.contains("price_changed"): return "The price has changed. Look again."
        case _ where why.contains("insufficient_funds"): return "You do not have enough money for this."
        case _ where why.contains("unsuitable_place"): return "This business cannot use this place."
        case _ where why.contains("company_full"): return "This business already has all the places it can."
        case _ where why.contains("in_grace"): return "New players cannot make a purchase this large yet."
        case _ where why.contains("outside_band"): return "That price is too far from what the place is worth."
        case _ where why.contains("place_listed"): return "Take it off the market first."
        case _ where why.contains("arrears"): return "Pay what you owe on this place first."
        case _ where why.contains(" "): return why
        default: return "The city did not accept this."
        }
    }
}

extension GameStore {
    func cityTown(_ key: CityKey) async -> CityShared.Town? {
        if CityShared.shared.town(key) == nil { await CityShared.shared.load(key) }
        return CityShared.shared.town(key)
    }

    private var playerCityKeys: [CityKey] {
        guard let state = engine?.state else { return [] }
        var keys: Set<CityKey> = [CityKey(countryCode: state.homeCountryCode, cityID: state.player.cityID)]
        for company in state.companies { keys.insert(CityKey(countryCode: company.countryCode, cityID: company.cityID)) }
        return keys.filter { !$0.cityID.isEmpty }.sorted { $0.text < $1.text }
    }

    func loadPlayerTowns() async {
        guard engine != nil else { return }
        for key in playerCityKeys { await CityShared.shared.load(key) }
        await syncCentreTenancies()
    }

    func refreshCityNews(online: OnlineSession) async {
        guard engine != nil, Date.now.timeIntervalSince(CityShared.shared.newsAt ?? .distantPast) >= 600 else { return }
        CityShared.shared.newsAt = .now
        for key in playerCityKeys {
            await CityShared.shared.load(key)
            await LandmarkShelf.shared.load(key, store: self, online: online)
        }
    }

    func keepCityNeighbours(_ key: CityKey, _ holders: [CityHolder]) {
        whenIdle { [weak self] in
            guard let self, self.engine?.cityNeighboursChange(key.townKey, holders: holders) == true else { return }
            self.act { (e: inout GameEngine) in e.rememberCityNeighbours(key.townKey, holders: holders) }
        }
    }

    func cityKey(of ref: AssetRef) -> (key: CityKey, placeID: String)? {
        guard let placeID = engine?.state.cityPlaceID(of: ref) else { return nil }
        let parts: [String] = placeID.split(separator: ".").map(String.init)
        guard parts.count > 2 else { return nil }
        return (CityKey(countryCode: parts[0], cityID: parts[1]), placeID)
    }

    func cityDeal(_ order: CityDealOrder, at choice: CityPlaceChoice, online: OnlineSession?) async -> CityDealOutcome {
        guard !cityNeedsAccount(order) else { return .refused("The city needs your account first.") }
        let key = CityKey(countryCode: choice.countryCode, cityID: choice.cityID)
        if await cityTown(key) != nil { return await cityDealOnline(order, at: choice, online: online) }
        if AccountGate.shared.cityIsShared() { return .refused(CityWords.unreachable) }
        return cityDealOffline(order, at: choice)
    }

    func cityReachable(for ref: AssetRef) async -> Bool {
        guard AccountGate.shared.cityIsShared(), let spot = cityKey(of: ref) else { return true }
        return await cityTown(spot.key) != nil
    }

    private func cityNeedsAccount(_ order: CityDealOrder) -> Bool {
        let settled: Bool = order.company.flatMap { (id: Int) -> AssetRef? in engine?.state.premises(ofBusiness: id).building } != nil
        var renting = false
        if case .rent = order { renting = true }
        return AccountGate.shared.stops(AccountNeeds.cityAction(hasPremises: settled, renting: renting))
    }

    private func cityDealOffline(_ order: CityDealOrder, at choice: CityPlaceChoice) -> CityDealOutcome {
        let result: CityDealResult? = act { (e: inout GameEngine) -> CityDealResult in
            switch order {
            case .buy:
                return e.buyCityPlace(placeID: choice.placeID, cityID: choice.cityID, countryCode: choice.countryCode, price: choice.price)
            case .buyFor(let company):
                return e.takeCityPlace(placeID: choice.placeID, companyID: company, cityID: choice.cityID, countryCode: choice.countryCode,
                                       amount: choice.price, buy: true, keepOtherPlaces: true)
            case .rent(let company, let replacing):
                return e.takeCityPlace(placeID: choice.placeID, companyID: company, cityID: choice.cityID, countryCode: choice.countryCode,
                                       amount: choice.monthlyRent, buy: false, keepOtherPlaces: !replacing)
            }
        }
        if case .done(let ref)? = result { return .done(ref) }
        return .refused(CityWords.refusal(result))
    }

    private func cityDealOnline(_ order: CityDealOrder, at choice: CityPlaceChoice, online: OnlineSession?) async -> CityDealOutcome {
        let key = CityKey(countryCode: choice.countryCode, cityID: choice.cityID)
        await CityShared.shared.register(self)
        var left: AssetRef?
        if case .rent(let company, true) = order { left = engine?.state.premises(ofBusiness: company).building }
        var args: [String: JSONScalar] = ["place": .string(choice.placeID)]
        let op: String
        let tenure: CityTenure
        let amount: Int
        switch order {
        case .rent(let company, _):
            op = "city_lease"
            tenure = .lease
            amount = 0
            args["company"] = .string("own.\(company)")
        case .buyFor, .buy:
            op = "city_buy"
            tenure = .own
            amount = choice.price
            args["atMost"] = .number(Double(choice.price))
        }
        do {
            _ = try await OnlineBackend.shared.runOnce(key: RequestKey.make(), op: op, args: args, device: DeviceIdentity.current)
        } catch {
            await CityShared.shared.load(key)
            return .refused(CityWords.refusal(error))
        }
        let deed = CityDeed(placeID: choice.placeID, countryCode: choice.countryCode, cityID: choice.cityID, tenure: tenure, price: amount, companyID: order.company)
        let ref: AssetRef? = act { (e: inout GameEngine) -> AssetRef? in e.adoptCityDeed(deed) } ?? nil
        if let ref { try? await OnlineBackend.shared.cityLink(place: deed.placeID, kind: ref.kind == .plot ? "plot" : "building", item: ref.id) }
        if let left, left != ref, let company = order.company { await cityLeave(left, companyID: company, online: online) }
        await online?.syncMarketMoney(store: self)
        await CityShared.shared.load(key)
        return .done(ref)
    }

    private func cityHold(_ placeID: String) async -> CityMineRead.Hold? {
        let mine: CityMineRead? = try? await CityShared.shared.service.cityMine()
        return mine?.holds.first { (h: CityMineRead.Hold) -> Bool in h.placeID == placeID }
    }

    private func cityHandBack(_ placeID: String) async throws {
        _ = try await OnlineBackend.shared.runOnce(key: RequestKey.make(), op: "city_give_up", args: ["place": .string(placeID)], device: DeviceIdentity.current)
    }

    private func cityLeave(_ building: AssetRef, companyID: Int, online: OnlineSession?) async {
        let spot = cityKey(of: building)
        var hold: CityMineRead.Hold?
        if let spot, await cityTown(spot.key) != nil { hold = await cityHold(spot.placeID) }
        if let spot, let hold, hold.tenure == "lease" {
            do { try await cityHandBack(spot.placeID) } catch {
                show("The old place is still rented. " + CityWords.refusal(error), tone: "warn")
                return
            }
            if hold.source != "saved" {
                act { (e: inout GameEngine) in _ = e.releaseCityDeed(placeID: spot.placeID) }
                return
            }
        }
        act { (e: inout GameEngine) in e.leaveRentedPlace(building, companyID: companyID) }
    }

    func cityGiveUp(companyID: Int, online: OnlineSession?) async -> Bool {
        let building: AssetRef? = engine?.state.premises(ofBusiness: companyID).building
        var held: (key: CityKey, placeID: String, source: String)?
        if let building, let spot = cityKey(of: building), await cityTown(spot.key) != nil, let hold = await cityHold(spot.placeID) {
            held = (spot.key, spot.placeID, hold.source)
        }
        guard let held else { return act({ (e: inout GameEngine) -> Bool in e.giveUpPremises(companyID: companyID) }) == true }
        if held.source == "saved" {
            guard act({ (e: inout GameEngine) -> Bool in e.giveUpPremises(companyID: companyID) }) == true else { return false }
            do { try await cityHandBack(held.placeID) } catch { show("You left, but the city still lists you there. " + CityWords.refusal(error), tone: "warn") }
        } else {
            do { try await cityHandBack(held.placeID) } catch {
                show(CityWords.refusal(error), tone: "warn")
                return false
            }
            act { (e: inout GameEngine) in _ = e.releaseCityDeed(placeID: held.placeID) }
        }
        await online?.syncMarketMoney(store: self)
        await CityShared.shared.load(held.key)
        return true
    }

    func citySellsDirectly(_ ref: AssetRef) async -> Bool {
        guard let spot = cityKey(of: ref), await cityTown(spot.key) != nil, let hold = await cityHold(spot.placeID) else { return false }
        return hold.tenure == "own" && hold.source != "saved"
    }

    func cityPermit(plot: Int, kind: BuildingKind, floors: Int) async -> String? {
        guard let spot = cityKey(of: AssetRef(kind: .plot, id: plot)) else { return nil }
        let offPhone: String? = AccountGate.shared.cityIsShared() ? CityWords.unreachable : nil
        guard await cityTown(spot.key) != nil else { return offPhone }
        guard let mine = try? await CityShared.shared.service.cityMine() else { return offPhone }
        guard let hold = mine.holds.first(where: { (h: CityMineRead.Hold) -> Bool in h.placeID == spot.placeID }), hold.tenure == "own" else { return nil }
        do { try await CityShared.shared.service.cityBuild(place: spot.placeID, kind: kind.rawValue, floors: floors) } catch { return CityWords.refusal(error) }
        if let style = engine?.state.buildStyle(plotID: plot) { try? await CityShared.shared.service.cityStyle(place: spot.placeID, style: style) }
        await CityShared.shared.load(spot.key)
        return nil
    }

    func cityRelink(_ key: CityKey) async {
        guard CityShared.shared.town(key) != nil, let state = engine?.state else { return }
        let built: [(place: String, item: Int)] = state.localCityHolders().compactMap { (holder: CityHolder) -> (place: String, item: Int)? in
            guard holder.placeID.hasPrefix(key.text + "."), let ref = state.cityRecord(placeID: holder.placeID)?.ref, ref.kind == .building else { return nil }
            return (holder.placeID, ref.id)
        }
        for one in built { try? await CityShared.shared.service.cityLink(place: one.place, kind: "building", item: one.item) }
    }

    func cityAsk(_ ref: AssetRef, price: Int?) async -> String? {
        guard let spot = cityKey(of: ref) else { return "The city did not accept this." }
        do { try await CityShared.shared.service.cityAsk(place: spot.placeID, price: price) } catch { return CityWords.refusal(error) }
        await CityShared.shared.load(spot.key)
        return nil
    }
}
