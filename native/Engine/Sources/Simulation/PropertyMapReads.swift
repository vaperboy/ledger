import Foundation
import GameCore
import Businesses
import Countries
import Property

public enum PropertyStatus: Equatable, Sendable {
    case emptyPlot
    case plotLet(PlotUse)
    case building(progress: Double, weeksLeft: Int)
    case rentedOut
    case usedByBusiness(String)
    case livedIn
    case empty
}

public struct PropertyItemRead: Equatable, Sendable, Identifiable {
    public var ref: AssetRef
    public var title: String
    public var projectID: Int?
    public var kind: BuildingKind
    public var status: PropertyStatus
    public var value: Double
    public var monthlyRent: Double
    public var unitsLet: Int
    public var units: Int
    public var floors: Int
    public var sizeM2: Double

    public var id: AssetRef { ref }
}

public struct PropertyDistrictRead: Equatable, Sendable, Identifiable {
    public var name: String
    public var valueIndex: Double
    public var items: [PropertyItemRead]

    public var id: String { name }
}

public struct PropertyCityRead: Equatable, Sendable, Identifiable {
    public var id: String
    public var name: String
    public var countryCode: String
    public var districts: [PropertyDistrictRead]
}

public struct PropertyMapRead: Equatable, Sendable {
    public var cities: [PropertyCityRead]
    public var totalValue: Double
    public var monthlyRent: Double
    public var dailyPayments: Double

    public var items: [PropertyItemRead] { cities.flatMap { $0.districts.flatMap(\.items) } }
}

private struct PropertyPlace: Hashable {
    var country: String
    var city: String
    var district: String
}

public extension GameEngine {
    func propertyMap() -> PropertyMapRead {
        let overview = buildOverview()
        let me = state.playerOwner
        var rents: [AssetRef: Double] = [:]
        for lease in state.leases where lease.landlord == me && lease.tenant != me { rents[lease.building, default: 0] += lease.monthlyRent }
        let projects = Dictionary(overview.projects.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        var found: [PropertyPlace: [PropertyItemRead]] = [:]
        var listed: Set<AssetRef> = []

        for read in overview.plots {
            guard let plot = state.plot(read.ref) else { continue }
            let project = read.projectID.flatMap { projects[$0] }
            let rent = rents[read.ref]
            let status: PropertyStatus
            if let project {
                status = .building(progress: project.progress, weeksLeft: project.weeksLeft)
            } else if rent != nil, let use = state.plotUse(of: read.ref) {
                status = .plotLet(use)
            } else {
                status = .emptyPlot
            }
            var floors = 0
            if let id = read.projectID, case .newBuilding(let planned)? = state.buildProject(id)?.project.scope { floors = planned }
            found[PropertyPlace(country: plot.country, city: plot.city, district: plot.district), default: []].append(PropertyItemRead(
                ref: read.ref, title: project.map(\.title) ?? "Plot in \(plot.district)", projectID: read.projectID, kind: project?.kind ?? read.intendedKind, status: status,
                value: read.value, monthlyRent: rent ?? 0, unitsLet: 0, units: 0, floors: floors, sizeM2: read.sizeM2))
            listed.insert(read.ref)
        }

        for read in overview.buildings {
            guard let building = state.building(read.ref) else { continue }
            let lease = rents[read.ref]
            var units = read.units
            var unitsLet = 0
            let status: PropertyStatus
            if lease != nil {
                status = .rentedOut
                unitsLet = units
            } else {
                switch read.usage {
                case .business(_, let name): status = .usedByBusiness(name)
                case .townTenants: status = .rentedOut; unitsLet = Int(saturating: (Double(units) * read.occupancy).rounded())
                case .rentedToPlayer: status = .rentedOut; unitsLet = units
                case .livedIn: status = .livedIn
                case .empty: status = .empty
                }
            }
            units = max(units, unitsLet)
            found[PropertyPlace(country: building.plot.country, city: building.plot.city, district: building.plot.district), default: []].append(PropertyItemRead(
                ref: read.ref, title: state.holdings.record(read.ref).map(state.marketPropertyTitle) ?? "Building", projectID: read.upgradeProjectID, kind: read.kind, status: status,
                value: read.value, monthlyRent: lease ?? read.monthlyRent, unitsLet: unitsLet, units: units, floors: read.floors, sizeM2: read.sizeM2))
            listed.insert(read.ref)
        }

        for record in state.holdings.held(by: me, kind: .building) where !listed.contains(record.ref) {
            let business = record.usedBy.flatMap { state.company($0) }
            let code = record.detail[BuildingDetail.country]?.string
            let cityID = record.detail[BuildingDetail.city]?.string ?? business?.cityID ?? state.player.cityID
            let country = code ?? data.countries.city(cityID, preferring: state.homeCountryCode)?.country.code ?? state.homeCountryCode
            let lease = rents[record.ref]
            let status: PropertyStatus = lease != nil ? .rentedOut : record.usedBy != nil ? .usedByBusiness(business?.name ?? "A business") : .empty
            let units = Int(saturating: (record.detail["units"]?.double ?? 1).rounded())
            found[PropertyPlace(country: country, city: cityID, district: PropertyMapNames.district(of: record.ref)), default: []].append(PropertyItemRead(
                ref: record.ref, title: PropertyMapNames.title(record, fallback: state.marketPropertyTitle(record)), projectID: nil, kind: PropertyMapNames.kind(record), status: status,
                value: state.marketAssetValue(record.ref), monthlyRent: lease ?? 0, unitsLet: lease != nil ? units : 0, units: units, floors: 0,
                sizeM2: record.detail[BuildingDetail.squareMetres]?.double ?? 0))
        }

        let order = BuildDistrictTemplates.all.map(\.name)
        let rank: (String) -> Int = { order.firstIndex(of: $0) ?? order.count }
        let grouped = Dictionary(grouping: found.keys) { PropertyPlace(country: $0.country, city: $0.city, district: "") }
        let home = state.player.cityID
        let cities = grouped.map { key, places in
            PropertyCityRead(
                id: key.city, name: data.countries[key.country]?.city(key.city)?.name ?? key.city, countryCode: key.country,
                districts: places.sorted { (rank($0.district), $0.district) < (rank($1.district), $1.district) }.map { place in
                    PropertyDistrictRead(name: place.district, valueIndex: state.districtIndex(country: place.country, city: place.city, name: place.district),
                                         items: (found[place] ?? []).sorted { $0.ref.id < $1.ref.id })
                })
        }.sorted { ($0.id == home ? 0 : 1, $0.name, $0.countryCode) < ($1.id == home ? 0 : 1, $1.name, $1.countryCode) }

        let items = cities.flatMap { $0.districts.flatMap(\.items) }
        let daily = contractStatuses.filter { $0.state != .settled && PropertyMapNames.subjects.contains($0.subject) }.reduce(0) { $0 + $1.dailyPayment }
        return PropertyMapRead(cities: cities, totalValue: items.reduce(0) { $0 + $1.value }, monthlyRent: items.reduce(0) { $0 + $1.monthlyRent }, dailyPayments: daily)
    }
}

private enum PropertyMapNames {
    static let subjects: Set<ContractSubject> = [.plot, .construction, .premises]

    static func district(of ref: AssetRef) -> String {
        let names = BuildDistrictTemplates.all
        let mixed = UInt64(bitPattern: Int64(ref.id)) &* 0x9E37_79B9_7F4A_7C15
        return names[Int((mixed >> 32) % UInt64(names.count))].name
    }

    static func kind(_ record: HoldingRecord) -> BuildingKind {
        let raw = record.detail[BuildingDetail.placeKind]?.string ?? record.detail["kind"]?.string ?? ""
        if let kind = BuildingKind(rawValue: raw) { return kind }
        switch raw {
        case "industrial": return .factory
        case "com": return .office
        case "res": return .apartments
        case "sto": return .warehouse
        default: return .office
        }
    }

    static func title(_ record: HoldingRecord, fallback: String) -> String {
        record.detail["name"]?.string ?? fallback
    }
}
