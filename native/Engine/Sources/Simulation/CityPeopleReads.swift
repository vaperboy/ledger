import Foundation
import GameCore
import Businesses
import Countries
import Property

public struct CityStaffHomeRow: Equatable, Sendable, Identifiable {
    public var staffID: Int
    public var name: String
    public var address: String
    public var home: PeopleStaffHome
    public var reasonText: String?

    public var id: Int { staffID }
}

public struct CityStaffFlat: Equatable, Sendable, Identifiable {
    public var placeID: String
    public var address: String
    public var room: Int
    public var taken: Int

    public var id: String { placeID }
}

public struct CityEasierPlace: Equatable, Sendable, Identifiable {
    public var placeID: String
    public var address: String
    public var minutes: Int
    public var monthlyRent: Int

    public var id: String { placeID }
}

public enum CityStaffBest: Equatable, Sendable { case flat, pay }

public struct CityFlatOffer: Equatable, Sendable, Identifiable {
    public var placeID: String
    public var address: String
    public var room: Int
    public var taken: Int
    public var minutes: Int
    public var rent: Double
    public var savedPercent: Int

    public var id: String { placeID }
    public var isFull: Bool { taken >= room }
}

public struct CityHireFlats: Equatable, Sendable {
    public var awayMinutes: Int
    public var offers: [CityFlatOffer]
}

extension CityTownView {
    func place(_ id: String) -> CityPlace? { town.index[id].map { read.places[$0].place } }

    var houses: [CityPlace] { read.places.map(\.place).filter { $0.kind == .house && $0.residents() > 0 } }

    func homes(_ wanted: [(place: CityPlace, distance: Int)]) -> [PeopleHome] {
        let schools = read.places.filter { $0.place.civic == "School" || $0.place.civic == "Nursery" }.map(\.id)
        let noisy = read.places.filter { held in
            held.holder?.trade.flatMap { CityZones.category(trade: $0) }.map { CityTuning.bundled.noisy.contains($0) } == true
        }.map(\.id)
        let all = houses
        let rent = all.reduce(0.0) { $0 + Double($1.baseRent) / Double($1.residents()) } / Double(max(1, all.count))
        let footfall = read.places.reduce(0.0) { $0 + Double($1.place.footfall) } / Double(max(1, read.places.count))
        return wanted.map { entry in
            let each = Double(entry.place.baseRent) / Double(max(1, entry.place.residents()))
            let surroundings = PeopleSurroundings(
                area: entry.place.area, schoolDistance: schools.compactMap { map.metres(entry.place.id, $0) }.min(),
                rentLevel: rent > 0 ? each / rent : 1, noisy: noisy.contains { map.nextTo(entry.place.id, $0) },
                busyness: footfall > 0 ? Double(entry.place.footfall) / footfall : 1)
            return PeopleHome(placeID: entry.place.id, residents: entry.place.residents(), rentPerPerson: each.rounded(), distance: entry.distance, surroundings: surroundings)
        }
    }

    func home(_ placeID: String) -> PeopleHome? {
        place(placeID).flatMap { $0.kind == .house ? homes([($0, 0)]).first : nil }
    }

    func shops(state: GameState, data: GameData) -> [PeopleShop] {
        let world = World(state: state, data: data)
        var found: [PeopleShop] = read.places.compactMap { held in
            guard let holder = held.holder, let trade = holder.trade, let bd = data.catalog[trade],
                  let inputs = read.customerInputs(for: held.id, priceLevels: prices, in: map) else { return nil }
            let company = state.companies.first { "own.\($0.id)" == holder.companyKey }
            if let company, !company.status.isLive { return nil }
            let price = company.map { Pricing.priceIndex($0, world) } ?? 1
            let parts = CityFootfall.parts(inputs, trade: trade, price: price, people: town.people, passing: town.passing)
            let asked = inputs.neighbours.filter { $0.trade == trade }.compactMap(\.priceLevel)
            var shop = PeopleShop(placeID: held.id, name: company?.name ?? bd.name, trade: trade, pull: parts.factor,
                                  draws: [.cheapest: parts.price, .busyStreet: parts.passing, .nearShops: parts.others, .transport: parts.stops],
                                  priceLevel: asked.isEmpty ? price : price / max(0.01, asked.reduce(0, +) / Double(asked.count)))
            if let company {
                let hours = LivingWorld.customerHours(state, data, companyID: company.id)
                let away = hours?.turnedAway ?? 0
                shop.quality = company.quality
                shop.waitShare = Double(away) / Double(max(1, away + (hours?.served ?? 0)))
                shop.word = Satisfaction.word(company, bd)
                shop.open = company.status == .open
                shop.companyID = company.id
            }
            return shop
        }
        found.sort { $0.placeID < $1.placeID }
        return found
    }

    func reachable(from home: String, shops: [PeopleShop]) -> [PeopleShop] {
        shops.compactMap { shop in
            guard map.walkable(home, shop.placeID), let distance = map.metres(home, shop.placeID) else { return nil }
            var near = shop
            near.distance = distance
            return near
        }
    }
}

extension GameState {
    mutating func clearCityStaffHomes(companyIndex i: Int) {
        var staff = self[staffAt: i]
        guard staff.contains(where: { $0.homeAsk > 0 || $0.looksForCloserJob }) else { return }
        for k in staff.indices {
            staff[k].homeAsk = 0
            staff[k].homeAskIsRent = false
            staff[k].looksForCloserJob = false
        }
        self[staffAt: i] = staff
    }

    func cityStaffHomes(companyIndex i: Int, placeID: String, view: CityTownView) -> [(member: StaffMember, home: PeopleStaffHome)] {
        let staff = self[staffAt: i]
        guard !staff.isEmpty else { return [] }
        let homes = view.homes(view.houses.compactMap { house in view.map.metres(house.id, placeID).map { (place: house, distance: $0) } })
        let mine = Set(localCityHolders().map(\.placeID))
        let tram = hasTramStop(near: placeID, view: view)
        return staff.compactMap { member in
            let flat = member.staffFlat.flatMap { id -> PeopleHome? in
                guard mine.contains(id), var home = homes.first(where: { $0.placeID == id }) else { return nil }
                home.rentPerPerson = 0
                return home
            }
            return CityStaffHomes.home(staffKey: "\(companies[i].id).\(member.id)", monthlyWage: member.monthlyWage, homes: homes, staffFlat: flat, tramStop: tram)
                .map { (member, $0) }
        }
    }

    mutating func refreshCityStaffHomes(companyIndex i: Int, placeID: String, view: CityTownView) {
        let found = cityStaffHomes(companyIndex: i, placeID: placeID, view: view)
        guard !found.isEmpty else { return }
        let homes = Dictionary(found.map { ($0.member.id, $0.home) }, uniquingKeysWith: { first, _ in first })
        var staff = self[staffAt: i]
        for k in staff.indices {
            let home = homes[staff[k].id]
            staff[k].homeAsk = Double(home?.askPercent ?? 0) / 100
            staff[k].homeAskIsRent = home?.reason == .rent
            staff[k].looksForCloserJob = home?.looksElsewhere == true
            if let home, !home.staffFlat {
                if let held = staff[k].homeRent, abs(held - home.rent) >= 1 { staff[k].homeRentWas = held }
                staff[k].homeRent = home.rent
            }
        }
        self[staffAt: i] = staff
    }
}

extension BuildRules {
    func runLodger(_ s: inout GameState, building: Building, name: String) {
        guard case .rentedToTown(var tenancy) = building.use, let lodger = tenancy.lodger, let kind = PeopleTuning.bundled.tenantKind(lodger.kind) else { return }
        let months = max(0, s.week - lodger.sinceWeek) * 12 / 52
        if months >= lodger.stayMonths {
            guard var current = s.building(building.assetRef) else { return }
            tenancy.lodger = nil
            current.use = .rentedToTown(tenancy)
            s.writeBuilding(current, value: s.buildingValue(building.assetRef))
            s.note("\(lodger.name) (\(kind.name.lowercased())) moved out of \(name).", tone: "n")
        } else {
            let key = "\(building.id)|\(lodger.name)|\(lodger.sinceWeek)"
            if months > (lodger.recordedMonth ?? 0), var current = s.building(building.assetRef) {
                let late = CityTenants.paysLate(kind, key: key, monthsStayed: months)
                tenancy.lodger?.recordedMonth = months
                tenancy.lodger?.lastLate = late
                tenancy.lodger?.lateMonths = (lodger.lateMonths ?? 0) + (late ? 1 : 0)
                current.use = .rentedToTown(tenancy)
                s.writeBuilding(current, value: s.buildingValue(building.assetRef))
            }
            if CityTenants.complains(kind, key: key, monthsStayed: months, talkedMonth: lodger.talkedMonth) {
                s.note("Neighbours complained about \(lodger.name) (\(kind.name.lowercased())) at \(name).", tone: "bad")
            }
        }
    }
}

public struct CityReachRead: Equatable, Sendable {
    public static let minutes = 5
    public var address: String
    public var homes: Int
    public var shops: Int

    public static var gridRadius: Double { Double(minutes * PeopleTuning.bundled.staff.walkPerMinute) / Double(CityPlace.cellM2).squareRoot() }
}

public struct CityStaffingRead: Equatable, Sendable {
    public var minutes: Int
    public var askPercent: Int
    public var hasStop: Bool
    public var rentLow: Bool
    public var hard: Bool { askPercent > 0 }
}

extension GameState {
    static let lostKey = "regularsLost"
}

public extension GameEngine {
    func cityStaffing(placeID: String) -> CityStaffingRead? {
        cityView(ofPlace: placeID).flatMap { staffing(placeID, view: $0, homes: houseHomes($0), typical: typicalRentPerMetre($0)) }
    }

    private func houseHomes(_ view: CityTownView) -> [PeopleHome] {
        view.homes(view.houses.map { (place: $0, distance: 0) })
    }

    private func typicalRentPerMetre(_ view: CityTownView) -> Double {
        let perMetre = view.read.places.filter { $0.place.floorM2 > 0 && $0.place.baseRent > 0 }
            .map { Double($0.place.baseRent) / Double($0.place.floorM2) }.sorted()
        return perMetre.isEmpty ? 0 : perMetre[perMetre.count / 2]
    }

    private func staffing(_ placeID: String, view: CityTownView, homes all: [PeopleHome], typical: Double) -> CityStaffingRead? {
        guard let place = view.place(placeID), place.floorM2 > 0, let key = GameState.cityKey(ofPlace: placeID) else { return nil }
        let homes = all.compactMap { home -> PeopleHome? in
            guard let distance = view.map.metres(home.placeID, placeID) else { return nil }
            var near = home
            near.distance = distance
            return near
        }
        let stops = view.read.customerInputs(for: placeID, transportStops: state.cityStops(key, map: view.map), in: view.map)?.transportStops ?? []
        let tram = !stops.isEmpty
        let drawn = (0..<15).compactMap { CityStaffHomes.home(staffKey: "new.\(placeID).\($0)", monthlyWage: 0, homes: homes, tramStop: tram) }
        guard !drawn.isEmpty else { return nil }
        let middle = drawn.sorted { $0.minutes < $1.minutes }[drawn.count / 2]
        return CityStaffingRead(minutes: middle.minutes, askPercent: middle.askPercent, hasStop: tram,
                                rentLow: Double(place.baseRent) / Double(place.floorM2) < typical)
    }

    func cityPlacesNearHomes(like placeID: String, limit: Int = 6) -> [CityEasierPlace] {
        guard let view = cityView(ofPlace: placeID), let place = view.place(placeID) else { return [] }
        let homes = houseHomes(view), typical = typicalRentPerMetre(view)
        guard let current = staffing(placeID, view: view, homes: homes, typical: typical) else { return [] }
        let uses = Set(place.uses)
        let candidates = view.read.places.filter { $0.status == .free && $0.place.floorM2 > 0 && $0.id != placeID && !uses.isDisjoint(with: $0.place.uses) }
            .map { (found: $0, gap: view.map.metres($0.id, placeID) ?? .max) }.sorted { ($0.gap, $0.found.id) < ($1.gap, $1.found.id) }.prefix(40)
        return Array(candidates.compactMap { entry -> CityEasierPlace? in
            let found = entry.found
            guard let read = staffing(found.id, view: view, homes: homes, typical: typical), !read.hard, read.minutes < current.minutes else { return nil }
            return CityEasierPlace(placeID: found.id, address: found.place.address, minutes: read.minutes, monthlyRent: found.monthlyRent)
        }.sorted { ($0.minutes, $0.placeID) < ($1.minutes, $1.placeID) }.prefix(limit))
    }

    func cityReach(placeID: String) -> CityReachRead? {
        guard let view = cityView(ofPlace: placeID), let place = view.place(placeID) else { return nil }
        let reach = CityReachRead.minutes * PeopleTuning.bundled.staff.walkPerMinute
        let near = { (id: String) -> Bool in view.map.metres(id, placeID).map { $0 <= reach } ?? false }
        return CityReachRead(address: place.address, homes: view.houses.filter { near($0.id) }.count,
                             shops: view.read.places.filter { $0.holder?.trade != nil && near($0.id) }.count)
    }

    private func cityView(ofPlace placeID: String) -> CityTownView? {
        GameState.cityKey(ofPlace: placeID).flatMap { state.cityTownView($0, data: data, engine: self) }
    }

    private func cityNames(ofPlace placeID: String) -> PeopleNames {
        let country = data.countries.resolve(String(placeID.prefix { $0 != "." }), orHome: state.homeCountryCode)
        return PeopleNames(first: country.firstNames, last: country.lastNames)
    }

    func cityResidents(homeID: String) -> [CityPerson] {
        guard let view = cityView(ofPlace: homeID), let home = view.home(homeID) else { return [] }
        return CityResidents.residents(of: home, names: cityNames(ofPlace: homeID))
    }

    func cityPersonCard(personID: String) -> PeopleDay? {
        let parts = personID.split(separator: "#").map(String.init)
        guard parts.count == 2, let index = Int(parts[1]), let view = cityView(ofPlace: parts[0]), let home = view.home(parts[0]),
              index >= 0, index < home.residents else { return nil }
        let person = CityResidents.person(home: home, index: index, names: cityNames(ofPlace: parts[0]))
        return days([person], of: home, in: view).first
    }

    func cityPeopleDays(homeID: String) -> [PeopleDay] {
        guard let view = cityView(ofPlace: homeID), let home = view.home(homeID) else { return [] }
        return days(CityResidents.residents(of: home, names: cityNames(ofPlace: homeID)), of: home, in: view)
    }

    private func days(_ people: [CityPerson], of home: PeopleHome, in view: CityTownView) -> [PeopleDay] {
        let workplaces = view.read.places.map(\.place).filter { $0.workers() > 0 }.compactMap { place in
            view.map.metres(home.placeID, place.id).map { PeopleWorkplace(placeID: place.id, kind: place.kind, jobs: place.workers(), distance: $0) }
        }
        let shops = view.reachable(from: home.placeID, shops: view.shops(state: state, data: data))
        return people.map { person in
            var day = CityShopping.day(person, workplaces: workplaces, shops: shops)
            day.homeAddress = view.place(home.placeID)?.address ?? ""
            day.workAddress = day.workplaceID.flatMap { view.place($0)?.address }
            return day
        }
    }

    private func shopCatchments(companyID: Int) -> (placeID: String, catchments: [PeopleCatchment])? {
        guard let record = state.premisesRecord(ofBusiness: companyID), let placeID = state.cityPlaceID(of: record.ref), let view = cityView(ofPlace: placeID) else { return nil }
        let shops = view.shops(state: state, data: data)
        guard shops.contains(where: { $0.placeID == placeID }) else { return nil }
        let homes = view.homes(view.houses.compactMap { house in
            view.map.walkable(house.id, placeID) ? view.map.metres(house.id, placeID).map { (place: house, distance: $0) } : nil
        })
        return (placeID, homes.map { PeopleCatchment(home: $0, shops: view.reachable(from: $0.placeID, shops: shops)) })
    }

    func cityShopRegulars(companyID: Int) -> PeopleRegularsRead? {
        if let record = state.premisesRecord(ofBusiness: companyID), state.cityPlaceID(of: record.ref) == nil {
            var placed = self
            placed.settleCity()
            guard placed.state.cityPlaceID(of: record.ref) != nil else { return nil }
            return placed.cityShopRegulars(companyID: companyID)
        }
        return shopCatchments(companyID: companyID).map { CityShopping.regulars(of: $0.placeID, catchments: $0.catchments, names: cityNames(ofPlace: $0.placeID)) }
    }

    func daysSinceVisit(companyID: Int, personID: String) -> Int? {
        let held = state.rest[GameState.lostKey]?[String(companyID)][personID] ?? .null
        return held.isNull ? nil : max(0, state.week * 7 + state.day - held.int)
    }

    mutating func noteRegularVisits(companyID: Int) {
        guard let found = shopCatchments(companyID: companyID) else { return }
        let names = cityNames(ofPlace: found.placeID)
        let all = CityShopping.allRegulars(of: found.placeID, catchments: found.catchments, names: names)
        let today = state.week * 7 + state.day
        var people = state.rest[GameState.lostKey]?[String(companyID)].object ?? [:]
        let before = people
        for id in all.kept { people[id] = nil }
        for id in all.lost where people[id] == nil { people[id] = .number(Double(today)) }
        people = people.filter { all.lost.contains($0.key) }
        guard people != before else { return }
        let next = people
        update { s, _, _ in
            var companies = s.rest[GameState.lostKey]?.object ?? [:]
            companies[String(companyID)] = next.isEmpty ? nil : .object(next)
            s.rest[GameState.lostKey] = companies.isEmpty ? nil : .object(companies)
        }
    }

    func cityQueueHint(companyID: Int) -> (hour: Int, role: String)? {
        guard let hours = customerHours(companyID: companyID), let peak = hours.average.indices.max(by: { hours.average[$0] < hours.average[$1] }),
              hours.average[peak] > 0, let role = recommendedRoles(companyID: companyID).first else { return nil }
        return (hours.openFrom + peak, role.name.lowercased())
    }

    func cityStaffHomeRows(companyID: Int) -> [CityStaffHomeRow] {
        guard let i = state.companyIndex(companyID), let record = state.premisesRecord(ofBusiness: companyID), let placeID = state.cityPlaceID(of: record.ref),
              let view = cityView(ofPlace: placeID) else { return [] }
        return state.cityStaffHomes(companyIndex: i, placeID: placeID, view: view).map { entry in
            CityStaffHomeRow(staffID: entry.member.id, name: state.people[entry.member.id]?.name ?? "", address: view.place(entry.home.placeID)?.address ?? "",
                             home: entry.home, reasonText: entry.home.reason.map { PeopleTuning.bundled.text($0) })
        }
    }

    func cityStaffBest(companyID: Int, staffID: Int) -> CityStaffBest? {
        guard let i = state.companyIndex(companyID), let member = state[staffAt: i].first(where: { $0.id == staffID }), member.staffFlat == nil,
              let record = state.premisesRecord(ofBusiness: companyID), let placeID = state.cityPlaceID(of: record.ref), let view = cityView(ofPlace: placeID),
              let now = cityStaffHomeRows(companyID: companyID).first(where: { $0.staffID == staffID }), now.home.askPercent > 0 || now.home.looksElsewhere else { return nil }
        let homes = view.homes(view.houses.compactMap { house in view.map.metres(house.id, placeID).map { (place: house, distance: $0) } })
        let tram = state.hasTramStop(near: placeID, view: view)
        for flat in cityStaffFlats(companyID: companyID) where flat.taken < flat.room {
            guard var home = homes.first(where: { $0.placeID == flat.placeID }) else { continue }
            home.rentPerPerson = 0
            let living = CityStaffHomes.home(staffKey: "\(companyID).\(staffID)", monthlyWage: member.monthlyWage, homes: homes, staffFlat: home, tramStop: tram)
            if living?.askPercent == 0 { return .flat }
        }
        return now.home.askPercent > 0 ? .pay : nil
    }

    func cityStaffFlats(companyID: Int) -> [CityStaffFlat] {
        guard let record = state.premisesRecord(ofBusiness: companyID), let placeID = state.cityPlaceID(of: record.ref),
              let view = cityView(ofPlace: placeID) else { return [] }
        let living = state.companies.indices.flatMap { state[staffAt: $0].compactMap(\.staffFlat) }
        return state.localCityHolders().compactMap { holder in
            view.place(holder.placeID).flatMap { place in
                place.kind == .house && place.residents() > 0
                    ? CityStaffFlat(placeID: place.id, address: place.address, room: place.residents(), taken: living.filter { $0 == place.id }.count) : nil
            }
        }.sorted { $0.placeID < $1.placeID }
    }

    func cityApplicantMinutes(companyID: Int, personIDs: [Int]) -> [Int: Int] {
        guard !personIDs.isEmpty, let record = state.premisesRecord(ofBusiness: companyID), let placeID = state.cityPlaceID(of: record.ref),
              let view = cityView(ofPlace: placeID) else { return [:] }
        let homes = view.homes(view.houses.compactMap { house in view.map.distance(house.id, placeID).map { (place: house, distance: $0) } })
        let tram = state.hasTramStop(near: placeID, view: view)
        var found: [Int: Int] = [:]
        for id in personIDs {
            let wage = state.people[id]?.askingMonthlyWage ?? 0
            found[id] = CityStaffHomes.home(staffKey: "\(companyID).\(id)", monthlyWage: wage, homes: homes, tramStop: tram)?.minutes
        }
        return found
    }

    func cityHireFlats(companyID: Int, personID: Int) -> CityHireFlats? {
        guard let record = state.premisesRecord(ofBusiness: companyID), let placeID = state.cityPlaceID(of: record.ref),
              let view = cityView(ofPlace: placeID), let ask = applicantAskPreview(personID: personID, companyID: companyID)?.ask else { return nil }
        let homes = view.homes(view.houses.compactMap { house in view.map.distance(house.id, placeID).map { (place: house, distance: $0) } })
        let tram = state.hasTramStop(near: placeID, view: view)
        let key = "\(companyID).\(personID)"
        guard let away = CityStaffHomes.home(staffKey: key, monthlyWage: ask, homes: homes, tramStop: tram) else { return nil }
        let rules = PeopleTuning.bundled.staff
        let offers = cityStaffFlats(companyID: companyID).compactMap { (flat: CityStaffFlat) -> CityFlatOffer? in
            guard var home = homes.first(where: { $0.placeID == flat.placeID }) else { return nil }
            let rent = home.rentPerPerson
            home.rentPerPerson = 0
            guard let living = CityStaffHomes.home(staffKey: key, monthlyWage: ask, homes: homes, staffFlat: home, tramStop: tram) else { return nil }
            return CityFlatOffer(placeID: flat.placeID, address: flat.address, room: flat.room, taken: flat.taken, minutes: living.minutes, rent: rent,
                                 savedPercent: min(rules.mostPercent, max(0, away.askPercent - living.askPercent) + rules.flatPerkPercent))
        }
        return CityHireFlats(awayMinutes: away.minutes, offers: offers)
    }

    func hireTerms(_ terms: Hiring.Terms, withFlat placeID: String?, companyID: Int, personID: Int) -> Hiring.Terms {
        var next = terms
        next.staffFlat = nil
        next.flatPercent = 0
        guard let placeID, let offer = cityHireFlats(companyID: companyID, personID: personID)?.offers.first(where: { $0.placeID == placeID }) else { return next }
        next.staffFlat = placeID
        next.flatPercent = offer.savedPercent
        return next
    }

    @discardableResult
    mutating func setStaffFlat(companyID: Int, staffID: Int, placeID: String?) -> Bool {
        guard let i = state.companyIndex(companyID), state[staffAt: i].contains(where: { $0.id == staffID }) else { return false }
        if let placeID, !cityStaffFlats(companyID: companyID).contains(where: { $0.placeID == placeID && $0.taken < $0.room }) { return false }
        update { s, _, _ in
            var staff = s[staffAt: i]
            for k in staff.indices where staff[k].id == staffID { staff[k].staffFlat = placeID }
            s[staffAt: i] = staff
        }
        let seen = self
        update { s, d, _ in s.refreshCityFootfall(companies: [i], data: d, engine: seen) }
        return true
    }

    private func lodgerSurroundings(_ building: Building) -> PeopleSurroundings {
        if let placeID = state.cityPlaceID(of: building.assetRef), let view = cityView(ofPlace: placeID), let home = view.home(placeID) { return home.surroundings }
        return PeopleSurroundings(area: GameState.area(district: building.plot.district, kind: building.kind))
    }

    func cityTenantOffers(building ref: AssetRef) -> [CityTenantOffer] {
        guard let building = state.building(ref), BuildingUse.homeKinds.contains(building.kind), building.use == .empty || building.isLetToTown else { return [] }
        let rules = BuildRules(state: state, data: data)
        let each: Double
        if case .rentedToTown(let tenancy) = building.use {
            each = tenancy.rentPerUnitMonthly
        } else {
            each = TownTenants.fairRentPerUnit(building, districtIndex: rules.districtIndex(of: building, state: state),
                                               cityRentLevel: rules.cityRentLevel(country: building.plot.country, city: building.plot.city, data: data), tuning: rules.property)
        }
        let country = data.countries.resolve(building.plot.country, orHome: state.homeCountryCode)
        let upkept = rules.property.condition.restorePerFullUpkeep - rules.property.condition.weeklyDecay
        return CityTenants.offers(unitID: "\(ref.id)", month: state.week * 12 / 52,
                                  fairMonthlyRent: each * Double(TownTenants.units(building, tuning: rules.property)),
                                  surroundings: lodgerSurroundings(building), names: PeopleNames(first: country.firstNames, last: country.lastNames))
            .map { offer in
                var found = offer
                found.conditionLostPerYear = max(0, offer.kind.wearPerWeek - upkept) * 52
                return found
            }
    }

    @discardableResult
    mutating func chooseCityTenant(building ref: AssetRef, offerID: String) -> Bool {
        guard let offer = cityTenantOffers(building: ref).first(where: { $0.id == offerID }), let found = state.building(ref), !state.isFrozen(ref) else { return false }
        if case .rentedToTown(let tenancy) = found.use, tenancy.lodger != nil { return false }
        if found.use == .empty, case .failure = setTownRent(building: ref) { return false }
        guard var building = state.building(ref), case .rentedToTown(var tenancy) = building.use else { return false }
        tenancy.lodger = CityLodger(kind: offer.kind.id, name: offer.name, sinceWeek: state.week, stayMonths: offer.stayMonths)
        building.use = .rentedToTown(tenancy)
        update { s, _, _ in s.writeBuilding(building, value: s.buildingValue(ref)) }
        return true
    }

    func cityTenant(building ref: AssetRef) -> CityLodger? {
        guard let building = state.building(ref), case .rentedToTown(let tenancy) = building.use else { return nil }
        return tenancy.lodger
    }

    @discardableResult
    mutating func endCityTenant(building ref: AssetRef) -> Bool {
        guard var building = state.building(ref), case .rentedToTown(var tenancy) = building.use, tenancy.lodger != nil else { return false }
        tenancy.lodger = nil
        building.use = .rentedToTown(tenancy)
        update { s, _, _ in s.writeBuilding(building, value: s.buildingValue(ref)) }
        return true
    }
}

private extension Building {
    var isLetToTown: Bool {
        if case .rentedToTown = use { return true }
        return false
    }
}
