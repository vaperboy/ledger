import Foundation
import GameCore
import Businesses
import Countries
import Property

public struct CityAddition: Equatable, Sendable, Identifiable, Codable {
    public var id: Int
    public var placeID: String
    public var kind: String

    public init(id: Int, placeID: String, kind: String) {
        self.id = id
        self.placeID = placeID
        self.kind = kind
    }
}

public struct CityStaffHeads: Equatable, Sendable {
    public var companyKey: String
    public var role: String
    public var heads: Int
}

public struct JobPressureLine: Equatable, Sendable, Identifiable {
    public var role: String
    public var title: String
    public var percent: Int
    public var id: String { role }
}

public struct JobPressureRead: Equatable, Sendable {
    public var roles: [JobPressureLine]
    public var travelPercent: Int
}

enum CityAdditions {
    static let key = "cityAdds"
    static let tram = "tram"
    static let park = "park"
    static let tramPassengers = 2000
    static let parkLift = 1.03
    static let tramRelief = 0.35
}

extension GameState {
    func cityAdditionList(_ town: String) -> [CityAddition] {
        guard case .object(let towns)? = rest[CityAdditions.key], let listed = towns[town]?.array else { return [] }
        return listed.map { CityAddition(id: $0["id"].int, placeID: $0["place"].string, kind: $0["kind"].string) }
    }

    func cityStops(_ town: String, map: CityNeighbourhood) -> [CityTransportStop] {
        cityAdditionList(town).compactMap { added in
            guard added.kind == CityAdditions.tram, let spot = map.plan.spots[added.placeID] else { return nil }
            let half = spot.side * CityPlan.cell / 2
            return CityTransportStop(x: (spot.x + half) / CityPlan.cell, y: (spot.y + half) / CityPlan.cell, passengers: CityAdditions.tramPassengers)
        }
    }

    func cityParkLift(_ town: String, placeID: String, map: CityNeighbourhood, on found: Double) -> Double {
        let near = cityAdditionList(town).contains { $0.kind == CityAdditions.park && ($0.placeID == placeID || map.walkable(placeID, $0.placeID)) }
        return near ? min(CityFootfall.highest, found * CityAdditions.parkLift) : found
    }

    mutating func refreshStaffTravel(companies: [Int], engine: GameEngine) {
        var reads: [String: (town: CityFootfall.Town, map: CityNeighbourhood)] = [:]
        for index in companies {
            let company = self.companies[index]
            var found = 1.0
            if let record = premisesRecord(ofBusiness: company.id), let placeID = cityPlaceID(of: record.ref) {
                let parts = placeID.split(separator: ".").map(String.init)
                if parts.count > 2 {
                    let key = parts[0] + "." + parts[1]
                    if reads[key] == nil, let town = CityTownCache.shared.town(key, make: {
                        engine.cityBaseRead(cityID: parts[1], countryCode: parts[0]).map(CityFootfall.town)
                    }) {
                        reads[key] = (town, town.read.neighbourhood())
                    }
                    if let held = reads[key], let inputs = held.town.read.customerInputs(for: placeID, transportStops: cityStops(key, map: held.map), in: held.map) {
                        let short = max(0, 1 - Double(inputs.residents + inputs.workers) / max(1, held.town.people))
                        let relief = inputs.transportStops.isEmpty ? 1 : CityAdditions.tramRelief
                        found = 1 + (JobMarket.travelMost - 1) * short * relief
                    }
                }
            }
            let rounded = (found * 1000).rounded() / 1000
            if rounded > 1 {
                self.companies[index].set(JobMarket.travelKey, JSONValue.number(rounded))
            } else if !company.value(JobMarket.travelKey).isNull {
                self.companies[index].set(JobMarket.travelKey, JSONValue.null)
            }
        }
    }
}

public extension GameEngine {
    func cityAdditions(_ town: String) -> [CityAddition] { state.cityAdditionList(town) }

    mutating func rememberCityAdditions(_ town: String, additions: [CityAddition]) {
        guard additions != state.cityAdditionList(town) else { return }
        update { s, _, _ in
            var towns: [String: JSONValue] = [:]
            if case .object(let held)? = s.rest[CityAdditions.key] { towns = held }
            towns[town] = .array(additions.map { JSONValue.object(["id": .number(Double($0.id)), "place": .string($0.placeID), "kind": .string($0.kind)]) })
            s.rest[CityAdditions.key] = .object(towns)
        }
    }

    mutating func rememberCityJobMarket(_ town: String, factors: [String: Double]) {
        var towns: [String: JSONValue] = [:]
        if case .object(let held)? = state.rest[JobMarket.demandKey] { towns = held }
        let dearer = factors.filter { $0.value > 1 }.mapValues { JSONValue.number($0) }
        let next: JSONValue? = dearer.isEmpty ? nil : .object(dearer)
        guard towns[town] != next else { return }
        towns[town] = next
        let stored = towns
        update { s, _, _ in s.rest[JobMarket.demandKey] = stored.isEmpty ? nil : .object(stored) }
    }

    func cityStaffHeads() -> [CityStaffHeads] {
        state.companies.filter { $0.status.isLive }.flatMap { company -> [CityStaffHeads] in
            var heads: [String: Int] = [:]
            for member in state.staff(of: company) where !member.isOffSeason && !member.isManager {
                heads[member.role, default: 0] += 1
            }
            return heads.keys.sorted().map { CityStaffHeads(companyKey: "own.\(company.id)", role: $0, heads: heads[$0] ?? 0) }
        }
    }

    func jobPressure(companyID: Int) -> JobPressureRead {
        guard let company = state.company(companyID) else { return JobPressureRead(roles: [], travelPercent: 0) }
        let tables = World(state: state, data: data).catalog.tables.roles
        var roles: [JobPressureLine] = []
        if case .object(let towns)? = state.rest[JobMarket.demandKey], case .object(let listed)? = towns[JobMarket.townKey(company)] {
            let hired = Set(state.staff(of: company).map(\.role))
            for role in listed.keys.sorted() where hired.contains(role) {
                let percent = Int(((JobMarket.demand(role: role, company: company, state: state) - 1) * 100).rounded())
                if percent > 0 { roles.append(JobPressureLine(role: role, title: tables[role]?.name ?? role, percent: percent)) }
            }
        }
        return JobPressureRead(roles: roles, travelPercent: Int(((JobMarket.travel(company) - 1) * 100).rounded()))
    }
}
