import Foundation
import GameCore
import Countries
import Finance
import Businesses
import Property
import LateGame

public struct OfficeSiteRead: Equatable, Sendable {
    public var tierID: String
    public var tierName: String
    public var desks: Int
    public var desksUsed: Int
    public var address: String
    public var cityName: String
    public var countryCode: String
    public var cityID: String
    public var placeID: String?
    public var rentMonthly: Double
    public var own: Bool
}

public struct DirectorSeatRead: Equatable, Sendable, Identifiable {
    public var id: String { role }
    public var role: String
    public var title: String
    public var what: String
    public var unlocked: Bool
    public var holderID: Int?
    public var holderName: String
    public var faceKey: String?
    public var wage: Double
    public var saves: Double
}

public struct DirectorCandidateRead: Equatable, Sendable, Identifiable {
    public var id: Int
    public var name: String
    public var faceKey: String?
    public var age: Int
    public var experienceYears: Int
    public var stars: Int
    public var wage: Double
    public var saves: Double
    public var keeps: Double { saves - (wage * GroupOfficeRules.employerFactor).rounded() }
}

public struct GroupOfficeRead: Equatable, Sendable {
    public var office: OfficeSiteRead?
    public var seats: [DirectorSeatRead]
    public var companies: Int
    public var seatsAbove: Int
    public var extraRate: Double
    public var extraMonthly: Double
    public var savedMonthly: Double
    public var seatsOpen: Bool { companies > seatsAbove }
    public var freeSeats: Int { seats.filter { $0.unlocked && $0.holderID == nil }.count }
}

public struct OwnOfficeRead: Equatable, Sendable, Identifiable {
    public var id: Int
    public var desks: Int
    public var cityName: String
    public var current: Bool
}

enum GroupOfficeRules {
    static let employerFactor = 1.14
    static let rentOverhead = 1.02
    static let monthsFactor = 52.0 / 12.0
    static let squareMetresADesk = 10.0
    static let candidateKey = "hqc"

    static func desks(of building: Building) -> Int { Int(building.plot.sizeM2 * Double(max(1, building.floors)) / squareMetresADesk) }

    static func tier(forDesks desks: Int, data: GameData) -> Headquarters.Tier? {
        let offices = Headquarters.tiers(data).filter { $0.id != "home" }
        return offices.last { $0.desks <= desks } ?? offices.first
    }

    static func spot(_ city: CityProfile) -> CityPlace? {
        let centre = CityLayout.places(city, .centre, blocks: 0..<CityLayout.initialBlocks(city, .centre))
        return centre.first { $0.kind == .office } ?? centre.first
    }

    static func savings(_ s: GameState, role: String, skill: Double, data: GameData) -> Double {
        guard Directors.roles.contains(role) else { return 0 }
        let rules = LateTuning.bundled.directors
        let open = s.companies.filter { $0.status == .open }
        let base = open.reduce(0) { $0 + CompanyCosts.groupCostBase($1) }
        let rate = GroupCostRule.rate(companies: s.liveCompanyCount)
        var weekly = base * rate * skill * rules.groupCut
        if role == Directors.finance {
            let w = World(state: s, data: data)
            weekly += open.reduce(0) { $0 + CompanyCosts.filings($1, w) } / s.directorFeeShare * (1 - rules.feeShare)
        }
        var monthly = weekly * monthsFactor
        if role == Directors.property {
            let rent = s.companies.filter { $0.status.isLive }.reduce(0.0) { sum, co in
                sum + PremisesLease.leases(s, businessID: co.id).reduce(0) { $0 + $1.monthlyRent }
            }
            monthly += rent * rules.rentCut * skill
        }
        return monthly.rounded()
    }
}

public extension GameEngine {
    func headOfficePlaceID() -> String? {
        guard let tier = Headquarters.tier(state, data), tier.id != "home" else { return nil }
        if let site = Headquarters.ownSite(state) { return state.holdings.record(site)?.detail[BuildingDetail.cityPlace]?.string }
        let cityID = state.rest[StateKey.headOffice]?["city"].string ?? state.player.cityID
        return cityProfile(cityID: cityID, countryCode: state.homeCountryCode).flatMap { GroupOfficeRules.spot($0)?.id }
    }

    func groupOffice() -> GroupOfficeRead {
        let tier = Headquarters.tier(state, data)
        var office: OfficeSiteRead?
        if let tier, tier.id != "home" {
            let site = Headquarters.ownSite(state)
            let record = site.flatMap { state.holdings.record($0) }
            let building = site.flatMap { state.building($0) }
            let cityID = building?.plot.city ?? state.rest[StateKey.headOffice]?["city"].string ?? state.player.cityID
            let code = building?.plot.country ?? state.homeCountryCode
            let profile = cityProfile(cityID: cityID, countryCode: code)
            let placeID = headOfficePlaceID()
            let address = profile.flatMap { p in placeID.flatMap { CityLayout.place(id: $0, city: p)?.address } } ?? ""
            office = OfficeSiteRead(tierID: tier.id, tierName: site == nil ? tier.name : "Your own building", desks: tier.desks, desksUsed: Headquarters.desksUsed(state),
                                    address: address, cityName: data.countries[code]?.city(cityID)?.name ?? cityID, countryCode: code, cityID: cityID, placeID: placeID,
                                    rentMonthly: Headquarters.officeRentDue(state, tier: tier, data: data), own: site != nil)
        }
        let staff = state.headOfficeStaff()
        let seats: [DirectorSeatRead] = Directors.roles.compactMap { id in
            guard let role = Headquarters.role(id, data) else { return nil }
            let held = staff.first { $0.role == id }
            let person = held.flatMap { state.people[$0.id] }
            return DirectorSeatRead(role: id, title: role.title, what: role.text, unlocked: held != nil || Headquarters.unlocked(state, id, data),
                                    holderID: held?.id, holderName: held?.str("name") ?? "", faceKey: person?.faceKey, wage: held?.monthlyWage ?? 0,
                                    saves: held == nil ? 0 : GroupOfficeRules.savings(state, role: id, skill: state.directorSkill(id) ?? 0, data: data))
        }
        let held = seats.filter { $0.holderID != nil }
        let cost = groupCost
        let pay = held.reduce(0) { $0 + $1.wage * GroupOfficeRules.employerFactor }
        let rent = held.isEmpty ? 0 : (office?.rentMonthly ?? 0) * GroupOfficeRules.rentOverhead
        return GroupOfficeRead(office: office, seats: seats, companies: cost.companies, seatsAbove: LateTuning.bundled.directors.seatsAbove,
                               extraRate: cost.rate, extraMonthly: jsRound(cost.weeklyExtra * GroupOfficeRules.monthsFactor),
                               savedMonthly: jsRound(held.reduce(0) { $0 + $1.saves } - pay - rent))
    }

    func ownOffices() -> [OwnOfficeRead] {
        let current = Headquarters.ownSite(state)?.id
        return state.buildingsOwned().filter { $0.kind == .office && (state.holdings.record($0.assetRef)?.usedBy == nil) }.map { building in
            OwnOfficeRead(id: building.id, desks: GroupOfficeRules.tier(forDesks: GroupOfficeRules.desks(of: building), data: data)?.desks ?? 0,
                          cityName: data.countries[building.plot.country]?.city(building.plot.city)?.name ?? building.plot.city, current: building.id == current)
        }
    }

    mutating func useOwnOffice(buildingID: Int) -> Headquarters.RentResult {
        var result = Headquarters.RentResult.bad
        update { s, data, _ in
            guard let building = s.buildingsOwned().first(where: { $0.id == buildingID && $0.kind == .office }),
                  s.holdings.record(building.assetRef)?.usedBy == nil,
                  let tier = GroupOfficeRules.tier(forDesks: GroupOfficeRules.desks(of: building), data: data) else { return }
            if Headquarters.desksUsed(s) > tier.desks { result = .desks; return }
            let old = s.rest[StateKey.headOffice] ?? .null
            s.rest[StateKey.headOffice] = .object(["tier": .string(tier.id), "city": .string(building.plot.city), "since": .number(Double(s.week)),
                                                   "perfAuto": old["perfAuto"], "set": .number(Double(s.week)), Headquarters.siteKey: .number(Double(buildingID))])
            result = .ok
        }
        return result
    }

    func directorCandidates(role: String) -> [DirectorCandidateRead] {
        let ids = state.rest[GroupOfficeRules.candidateKey]?[role].array.map(\.int) ?? []
        return ids.compactMap { state.people[$0] }.filter { $0.employerID == 0 }.map { p in
            let claimed = p.claimedSkill > 0 ? p.claimedSkill : p.skill
            return DirectorCandidateRead(id: p.id, name: p.name, faceKey: p.faceKey, age: p.age, experienceYears: Int(p.num("exp")),
                                         stars: max(1, min(5, Int(saturating: (claimed / 20).rounded()))), wage: p.askingMonthlyWage,
                                         saves: GroupOfficeRules.savings(state, role: role, skill: min(1, max(0, claimed / 100)), data: data))
        }
    }

    mutating func findDirectors(role: String, paid: Bool) -> Bool {
        var found = false
        update { s, data, _ in
            guard let people = Headquarters.search(&s, role: role, mode: paid ? .ad : .network, data: data) else { return }
            var value = s.rest[GroupOfficeRules.candidateKey] ?? .object([:])
            value[role] = .array(people.map { .number(Double($0.id)) })
            s.rest[GroupOfficeRules.candidateKey] = value
            found = true
        }
        return found
    }

    func directorRoom(role: String) -> Headquarters.RoomResult { Headquarters.room(state, role: role, data: data) }

    @discardableResult
    mutating func letDirectorGo(personID: Int) -> Bool {
        var done = false
        update { s, _, _ in done = Headquarters.fire(&s, personID: personID) }
        return done
    }
}
