import Foundation
import GameCore
import Property
import Simulation
import OnlineLogic

enum SharedBuildRoute: Hashable, Sendable {
    case city(countryCode: String, cityID: String)
    case centre(countryCode: String, cityID: String, placeID: String)
    case centreSetup(countryCode: String, cityID: String, placeID: String)
    case ventureStart(countryCode: String, cityID: String, placeID: String)
    case venture(id: String)
    case popup(countryCode: String, cityID: String, placeID: String)
}

struct SharedBuildCity: Equatable, Sendable {
    var centres: [CityCentreRow] = []
    var specials = CitySpecials(landmarks: [], rare: [], popups: [])
    var ventures: [CityVenture] = []
    var tenancies: [CityTenancy] = []
}

enum SharedBuildState: Equatable, Sendable {
    case loading
    case unavailable(String)
    case loaded(SharedBuildCity)
}

enum SharedPlaceOption: Equatable, Sendable {
    case openCentre
    case seeCentre(CityCentreRow)
    case startVenture
    case seeVenture(CityVenture)
    case openPopup
    case seePopup(CityPopup)
    case landmark(CityLandmark)

    static let centreAreas: Set<CityArea> = [.centre, .suburbs]
    static let centreFloor = 1200

    static func make(_ place: CityPlaceRead, city: SharedBuildCity) -> [SharedPlaceOption] {
        var out: [SharedPlaceOption] = []
        if let landmark = city.specials.landmarks.first(where: { $0.placeID == place.id }) { out.append(.landmark(landmark)) }
        let venture = city.ventures.first { $0.placeID == place.id && $0.status != .cancelled && $0.status != .sold }
        if let venture { out.append(.seeVenture(venture)) }
        if let centre = city.centres.first(where: { $0.placeID == place.id }) {
            out.append(.seeCentre(centre))
        } else if place.status == .mine && place.holder?.tenure == .own && venture == nil {
            if place.place.floorM2 == 0 {
                out.append(.startVenture)
            }
            if centreAreas.contains(place.place.area) && (place.place.floorM2 == 0 || place.place.floorM2 >= centreFloor) { out.append(.openCentre) }
        }
        if let popup = city.specials.popups.first(where: { $0.placeID == place.id }) {
            out.append(.seePopup(popup))
        } else if place.status == .free && !place.place.role.heldByState {
            out.append(.openPopup)
        }
        return out
    }
}

enum SharedBuildWords {
    static func refusal(_ error: Error) -> String {
        guard case OnlineError.rejected(let why) = error else { return error.localizedDescription }
        let words: [(String, String)] = [
            ("too_many_units", "Each shop would be too small. Choose fewer shops."),
            ("invalid_name", "That name is not allowed."),
            ("has_tenants", "Shops are still let. The centre closes when they are empty."),
            ("venture_open", "A joint build is already running here."),
            ("below_contract", "The price must repay the loan and the builder fee."),
            ("not_in_season", "This pop-up is not in season."),
            ("popup_limit", "You already run as many pop-ups as you can."),
            ("zone_refused", "The town does not allow that here."),
            ("own_listing", "You cannot deal with your own account."),
            ("already_signed", "You have already signed."),
            ("too_small", "This is too small to raise money for."),
            ("not_yet", "This is not possible yet."),
            ("closed", "This offer has ended."),
            ("not_held", "You do not hold this place."),
            ("friends_only", "Only friends can be invited.")]
        if let found = words.first(where: { why.contains($0.0) }) { return found.1 }
        return CityWords.refusal(error)
    }
}

extension GameStore {
    func sharedBuildCity(_ key: CityKey) async -> SharedBuildState {
        let service = OnlineBackend.shared
        do {
            let specials = try await service.citySpecials(country: key.countryCode, city: key.cityID)
            let centres = try await service.centreList(country: key.countryCode, city: key.cityID)
            let ventures = try await service.ventureMine()
            let tenancies = try await service.centreMine()
            syncCentres(tenancies)
            return .loaded(SharedBuildCity(centres: centres, specials: specials, ventures: ventures, tenancies: tenancies))
        } catch {
            return .unavailable(SharedBuildWords.refusal(error))
        }
    }

    func syncCentreTenancies() async {
        guard let tenancies = try? await OnlineBackend.shared.centreMine() else { return }
        syncCentres(tenancies)
    }

    private func syncCentres(_ tenancies: [CityTenancy]) {
        guard let engine else { return }
        var next: GameEngine = engine
        next.syncCityTenancies(tenancies)
        guard next.state != engine.state else { return }
        act { (e: inout GameEngine) in e.syncCityTenancies(tenancies) }
    }

    func sharedMoneyOp(_ op: String, args: [String: JSONScalar], online: OnlineSession?) async -> String? {
        do {
            _ = try await OnlineBackend.shared.runOnce(key: RequestKey.make(), op: op, args: args, device: DeviceIdentity.current)
        } catch {
            return SharedBuildWords.refusal(error)
        }
        await online?.syncMarketMoney(store: self)
        await syncCentreTenancies()
        return nil
    }

    func rentCentreUnit(place: String, unit: Int, companyID: Int, atMost: Int, online: OnlineSession?) async -> String? {
        await sharedMoneyOp("centre_rent", args: ["place": .string(place), "unit": .number(Double(unit)), "company": .string("own.\(companyID)"),
                                                  "atMost": .number(Double(atMost))], online: online)
    }

    func leaveCentreUnit(place: String, unit: Int, online: OnlineSession?) async -> String? {
        do { try await OnlineBackend.shared.centreLeave(place: place, unit: unit) } catch { return SharedBuildWords.refusal(error) }
        await online?.syncMarketMoney(store: self)
        await syncCentreTenancies()
        return nil
    }

    func signVenture(_ venture: CityVenture, online: OnlineSession?) async -> String? {
        await sharedMoneyOp("venture_sign", args: ["venture": .string(venture.id), "loan": .number(Double(venture.loan))], online: online)
    }

    func sellVentureToCity(_ id: String, online: OnlineSession?) async -> String? {
        await sharedMoneyOp("venture_sell_city", args: ["venture": .string(id)], online: online)
    }

    func buyOutVenture(_ id: String, online: OnlineSession?) async -> String? {
        await sharedMoneyOp("venture_buy_out", args: ["venture": .string(id)], online: online)
    }

    func openPopup(place: String, kind: CityPopupKind, weeks: Int, companyID: Int?, atMost: Int, online: OnlineSession?) async -> String? {
        var args: [String: JSONScalar] = ["place": .string(place), "kind": .string(kind.rawValue), "weeks": .number(Double(weeks)), "atMost": .number(Double(atMost))]
        if let companyID { args["company"] = .string("own.\(companyID)") }
        return await sharedMoneyOp("popup_open", args: args, online: online)
    }
}
