import Foundation
import Observation
import GameCore
import Businesses
import Countries
import Simulation

struct RoadCompanyRead: Decodable, Equatable, Sendable {
    var name: String
    var vans: Int
    var cars: Int
    var night: Bool
    var mine: Bool
    var companyKey: String?
    var placeID: String?

    var trips: Int { vans + cars }
}

struct RoadStreetRead: Decodable, Equatable, Sendable, Identifiable {
    var street: String
    var area: Int
    var trips: Int
    var room: Int
    var level: Int
    var since: Double?
    var companies: [RoadCompanyRead]

    var id: String { street }
    var name: String { RoadText.street(street) }
    var mine: Bool { companies.contains { $0.mine } }
}

struct RoadProjectRead: Decodable, Equatable, Sendable, Identifiable {
    var id: String
    var street: String
    var kind: String
    var status: String
    var works: Int
    var purchases: Int
    var doneAt: Double?
    var noticeEnds: Double?
    var places: [String]
}

struct RoadFreeRead: Decodable, Equatable, Sendable {
    var placeID: String
    var address: String
    var landM2: Int
}

struct RoadFactsRead: Decodable, Equatable, Sendable {
    var busy: Bool
    var jobs: Bool
    var landmark: Bool
    var footfall: Int? = nil
}

struct RoadPointsRead: Decodable, Equatable, Sendable {
    var busy: Int
    var jobs: Int
    var landmark: Int
}

struct RoadFirmRead: Decodable, Equatable, Sendable, Identifiable, Hashable {
    var ownerID: String
    var companyKey: String
    var name: String
    var owner: String?

    var id: String { ownerID + "|" + companyKey }
}

struct RoadTakingRead: Decodable, Equatable, Sendable, Identifiable {
    var id: String
    var placeID: String
    var address: String
    var countryCode: String
    var cityID: String
    var street: String
    var tenure: String
    var value: Int
    var bonus: Int
    var moving: Int
    var total: Int
    var status: String
    var deadline: Double
    var suitEnds: Double?
    var paid: Int?
    var free: RoadFreeRead?
    var courtFee: Int
    var firmFee: Int
    var facts: RoadFactsRead
    var points: RoadPointsRead
    var more: Int
    var moved: Int
    var firmMore: Int
    var firmMoved: Int
    var firms: [RoadFirmRead]

    var open: Bool { status == "offered" || status == "accepted" || status == "sued" }
}

struct RoadStateRead: Decodable, Equatable, Sendable {
    var streets: [RoadStreetRead]
    var balance: Int
    var income: [String: Int]
    var mine: [String: Int]
    var projects: [RoadProjectRead]
    var takings: [RoadTakingRead]
    var tollPerTrip: Int
}

struct RoadPlanPlace: Decodable, Equatable, Sendable, Identifiable {
    var placeID: String
    var address: String
    var owner: String?
    var tenure: String?
    var total: Int

    var id: String { placeID }
}

struct RoadPlanRead: Decodable, Equatable, Sendable {
    var street: String
    var kind: String
    var trips: Int
    var room: Int
    var roomAfter: Int
    var places: [RoadPlanPlace]
    var works: Int
    var purchases: Int
    var balance: Int
    var weeks: Int
}

extension SupabaseOnlineService {
    func roadState(country: String, city: String) async throws -> RoadStateRead {
        try decode(RoadStateRead.self, try await rpcData("road_state", ["p_country": country, "p_city": city]))
    }

    func roadPlan(country: String, city: String, street: String, kind: String) async throws -> RoadPlanRead {
        try decode(RoadPlanRead.self, try await rpcData("road_plan", ["p_country": country, "p_city": city, "p_street": street, "p_kind": kind]))
    }

    func roadStart(key: UUID, country: String, city: String, street: String, kind: String) async throws {
        _ = try await rpcData("road_start", ["p_key": key.uuidString, "p_country": country, "p_city": city, "p_street": street, "p_kind": kind])
    }

    func roadAccept(_ taking: String) async throws {
        _ = try await rpcData("road_accept", ["p_taking": taking])
    }

    func roadSue(_ taking: String, firm: RoadFirmRead?) async throws {
        var params: [String: Any] = ["p_taking": taking]
        if let firm {
            params["p_firm"] = firm.ownerID
            params["p_firm_company"] = firm.companyKey
        }
        _ = try await rpcData("road_sue", params)
    }

    func roadNight(companyKey: String, on: Bool) async throws {
        _ = try await rpcData("road_night_set", ["p_company_key": companyKey, "p_on": on])
    }

    func roadVehicleTax(country: String, city: String, amount: Int) async throws {
        _ = try await rpcData("road_vehicle_tax", ["p_country": country, "p_city": city, "p_amount": amount])
    }
}

enum RoadTrouble: Equatable, Sendable { case signedOut, noAnswer }

@MainActor @Observable final class RoadStore {
    static let shared = RoadStore()

    private(set) var states: [String: RoadStateRead] = [:]
    private(set) var revision = 0
    private(set) var troubles: [String: RoadTrouble] = [:]

    var failed: Set<String> { Set(troubles.keys) }

    func trouble(_ key: CityKey) -> RoadTrouble? { troubles[key.text] }

    func retry(_ key: CityKey, store: GameStore) async {
        troubles[key.text] = nil
        await load(key, store: store)
    }

    func state(_ key: CityKey) -> RoadStateRead? { states[key.text] }

    func hold(_ read: RoadStateRead, key: CityKey) {
        if states[key.text] != read {
            states[key.text] = read
            revision += 1
        }
        troubles[key.text] = nil
    }

    func load(_ key: CityKey, store: GameStore) async {
        guard let service = ServerWorldStore.shared.service, !key.cityID.isEmpty else {
            troubles[key.text] = .signedOut
            return
        }
        do {
            let tax: Int = store.engine.map { Int(saturating: $0.roadTax(countryCode: key.countryCode, cityID: key.cityID).fourWeeks) } ?? 0
            if tax > 0 { try? await service.roadVehicleTax(country: key.countryCode, city: key.cityID, amount: tax) }
            let read: RoadStateRead = try await service.roadState(country: key.countryCode, city: key.cityID)
            hold(read, key: key)
            let levels: [String: Int] = Dictionary(read.streets.map { ($0.street, $0.level) }, uniquingKeysWith: max)
            store.act { (e: inout GameEngine) in e.applyTraffic(countryCode: key.countryCode, cityID: key.cityID, streets: levels) }
        } catch {
            troubles[key.text] = .noAnswer
        }
    }

    func sync(store: GameStore) async {
        guard let engine = store.engine else { return }
        var keys: Set<CityKey> = []
        for company in engine.state.companies where company.status.isLive && !company.cityID.isEmpty {
            keys.insert(CityKey(countryCode: company.countryCode, cityID: company.cityID))
        }
        for key in keys.sorted(by: { $0.text < $1.text }).prefix(4) { await load(key, store: store) }
    }

    func night(companyID: Int, on: Bool, store: GameStore) async {
        store.act { (e: inout GameEngine) in e.setNightDelivery(companyID: companyID, on) }
        do { try await ServerWorldStore.shared.service?.roadNight(companyKey: "own.\(companyID)", on: on) } catch {
            store.show(RoadStore.refusal(error), tone: "warn")
        }
    }

    static func refusal(_ error: Error) -> String {
        if case OnlineError.notAvailable = error { return OnlineError.notAvailableLine }
        guard case OnlineError.rejected(let code) = error else { return "Not available right now. Try again soon." }
        switch code {
        case "insufficient_funds": return "Not enough money."
        case "road_closed": return "The time for that has passed."
        case "road_busy": return "That street already has road works."
        case "road_taking": return "The city is already taking this place."
        case "road_firm": return "That law firm cannot take your case."
        default: return "Not possible right now."
        }
    }
}

enum RoadText {
    static func reason(_ trouble: RoadTrouble) -> String {
        switch trouble {
        case .signedOut: return "Sign in to see traffic."
        case .noAnswer: return "Could not load traffic. Try again."
        }
    }

    static func street(_ key: String) -> String {
        let words: String = key.split(separator: ":", maxSplits: 1).last.map(String.init) ?? key
        return words.trimmingCharacters(in: .whitespaces)
    }

    static func days(until: Double, now: Date = Date()) -> Int {
        max(0, Int(((until - now.timeIntervalSince1970) / 86_400).rounded(.up)))
    }

    static func realDays(_ n: Int) -> String { RealTimeWords.days(n) }

    static func wait(until: Double, now: Date = Date()) -> String { realDays(max(1, days(until: until, now: now))) }

    static func lose(more: Int, moved: Int) -> Int { max(0, 100 - more - moved) }

    static func chance(more: Int, moved: Int) -> String { "\(Int((Double(more + moved) / 10).rounded())) in 10" }
}
