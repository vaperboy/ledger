import Foundation
import GameCore
import Countries
import Property
import Simulation

enum PropertyThingStatus: Equatable, Sendable {
    case emptyPlot
    case plotLet
    case building(progress: Double, weeksLeft: Int)
    case rentedOut
    case business(String)
    case livedIn
    case empty
}

enum PropertyGroup: String, CaseIterable, Sendable {
    case needsYou = "Needs you"
    case goingUp = "Going up"
    case rentedOut = "Rented out"
    case usedByYou = "Used by you"
}

enum PropertyFilter: String, CaseIterable, Sendable {
    case all = "All", land = "Land", building = "Being built", buildings = "Buildings", rentedOut = "Rented out"

    func keeps(_ thing: PropertyThing) -> Bool {
        switch thing.status {
        case .emptyPlot: return self == .all || self == .land
        case .building: return self == .all || self == .building
        case .plotLet, .rentedOut: return self == .all || self == .rentedOut
        case .business, .livedIn, .empty: return self == .all || self == .buildings
        }
    }

    static func offered(_ things: [PropertyThing]) -> [PropertyFilter] {
        allCases.filter { (f: PropertyFilter) -> Bool in things.contains { f.keeps($0) } }
    }
}

struct PropertyThing: Equatable, Sendable, Identifiable {
    var ref: AssetRef
    var projectID: Int?
    var kind: BuildingKind?
    var status: PropertyThingStatus
    var district: String
    var value: Double
    var monthlyRent: Double
    var unitsLet: Int
    var units: Int
    var floors: Int
    var sizeM2: Double
    var frozen: Bool

    var id: String {
        if let projectID, isSite { return "build-project-\(projectID)" }
        return Self.placeID(ref)
    }

    static func placeID(_ ref: AssetRef) -> String { ref.kind == .plot ? "build-plot-\(ref.id)" : "build-building-\(ref.id)" }

    var isSite: Bool {
        if case .building = status { return true }
        return false
    }

    var isLand: Bool {
        switch status {
        case .emptyPlot, .plotLet: return true
        default: return false
        }
    }

    var route: NavRoute {
        if let projectID, isSite { return .buildProject(projectID) }
        return ref.kind == .plot ? .plot(ref.id) : .building(ref.id)
    }

    var group: PropertyGroup {
        if frozen { return .needsYou }
        switch status {
        case .emptyPlot, .empty: return .needsYou
        case .building: return .goingUp
        case .plotLet, .rentedOut: return .rentedOut
        case .business, .livedIn: return .usedByYou
        }
    }

    var shape: BuildShape {
        if isSite { return .site }
        if isLand { return .plot }
        return kind.map { (k: BuildingKind) -> BuildShape in BuildShape(kind: k) } ?? .flats
    }

    var title: String {
        let name: String = kind?.title ?? "Building"
        switch status {
        case .emptyPlot: return "Empty plot"
        case .plotLet: return "Plot"
        case .building: return floors > 1 ? "\(name), \(BuildText.floors(floors))" : name
        default: return units > 1 && (kind == .apartments) ? "Flats, \(units) homes" : name
        }
    }

    var line: String {
        if frozen { return "\(district), payment late" }
        switch status {
        case .emptyPlot: return "\(district), \(BuildText.size(sizeM2))"
        case .plotLet: return "\(district), land let"
        case .building(_, let weeksLeft): return "\(district), done in \(BuildText.weeks(weeksLeft))"
        case .rentedOut: return units > 1 && unitsLet > 0 ? "\(district), \(unitsLet) of \(units) let" : "\(district), rented out"
        case .business(let name): return "\(district), \(name) works here"
        case .livedIn: return "\(district), you live here"
        case .empty: return "\(district), earns nothing"
        }
    }

    func figure(money: (Double) -> String) -> String {
        if frozen { return "Pay" }
        switch status {
        case .emptyPlot, .empty: return "Use it"
        case .building(let progress, _): return Figures.percent(progress, decimals: 0)
        case .plotLet, .rentedOut: return monthlyRent > 0 ? "+" + money(monthlyRent) : "Waiting"
        case .business: return "No rent"
        case .livedIn: return "Home"
        }
    }

    static func make(_ item: PropertyItemRead, district: String, frozen: Bool) -> PropertyThing {
        let kind: BuildingKind? = item.kind
        let status: PropertyThingStatus
        switch item.status {
        case .emptyPlot: status = .emptyPlot
        case .plotLet: status = .plotLet
        case .building(let progress, let weeksLeft): status = .building(progress: progress, weeksLeft: weeksLeft)
        case .rentedOut: status = .rentedOut
        case .usedByBusiness(let name): status = .business(name)
        case .livedIn: status = .livedIn
        case .empty: status = .empty
        }
        return PropertyThing(ref: item.ref, projectID: item.projectID, kind: kind, status: status, district: district, value: item.value,
                             monthlyRent: item.monthlyRent, unitsLet: item.unitsLet, units: item.units, floors: item.floors,
                             sizeM2: item.sizeM2, frozen: frozen)
    }
}

struct PropertyCityView: Equatable, Sendable, Identifiable {
    var id: String
    var name: String
    var things: [PropertyThing]
}

struct BuildRootSummary: ScreenSummary {
    var cities: [PropertyCityView] = []
    var totalValue: Double = 0
    var monthlyRent: Double = 0
    var dailyPayments: Double = 0
    var builders: Int = 0
    var homeCityID: String = ""
    var homeCityName: String = ""
    var places: [OfferedPlace] = []
    var towns: [CityTownFact] = []
    var homeCountryCode: String = ""

    var things: [PropertyThing] { cities.flatMap { $0.things } }
    var isEmpty: Bool { things.isEmpty }

    func city(_ id: String) -> PropertyCityView {
        if let found = cities.first(where: { $0.id == id }) { return found }
        if let place = places.first(where: { $0.cityID == id }) { return PropertyCityView(id: id, name: place.cityName, things: []) }
        if let town = towns.first(where: { $0.id == id }) { return PropertyCityView(id: id, name: town.name, things: []) }
        if let home = cities.first(where: { $0.id == homeCityID }), !home.things.isEmpty { return home }
        if let first = cities.first(where: { !$0.things.isEmpty }) { return first }
        return PropertyCityView(id: homeCityID, name: homeCityName, things: [])
    }

    static func make(_ e: GameEngine, towns: [String: CityTownState] = [:]) -> BuildRootSummary {
        let map: PropertyMapRead = e.propertyMap()
        var s = BuildRootSummary()
        s.cities = map.cities.map { (city: PropertyCityRead) -> PropertyCityView in
            var things: [PropertyThing] = []
            for district in city.districts {
                for item in district.items where BuildMapLayout.districtNames.contains(district.name) {
                    things.append(PropertyThing.make(item, district: district.name, frozen: e.frozenReason(item.ref) != nil))
                }
            }
            return PropertyCityView(id: city.id, name: city.name, things: things)
        }
        for company in e.state.companies where !s.cities.contains(where: { $0.id == company.cityID }) {
            guard let found = e.data.countries[company.countryCode]?.city(company.cityID) else { continue }
            s.cities.append(PropertyCityView(id: company.cityID, name: found.name, things: []))
        }
        s.totalValue = s.things.reduce(0) { (sum: Double, t: PropertyThing) -> Double in sum + t.value }
        s.monthlyRent = s.things.reduce(0) { (sum: Double, t: PropertyThing) -> Double in sum + t.monthlyRent }
        s.dailyPayments = map.dailyPayments
        s.builders = e.buildOverview().builders.count
        s.places = OfferedPlace.all(e, towns: towns)
        s.homeCityID = e.homeBuildCityID
        s.homeCityName = e.buildCities().first { $0.id == e.homeBuildCityID }?.name ?? ""
        s.homeCountryCode = e.state.homeCountryCode
        s.towns = e.cityTownFacts(map: map)
        return s
    }
}
