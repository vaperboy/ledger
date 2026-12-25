import Foundation
import GameCore
import Property
import Simulation

struct CityMapVan: Equatable, Sendable {
    var id: Int
    var placeID: String
    var toPlaceID: String
    var progressPercent: Int
}

struct CityMapCrowd: Equatable, Sendable {
    var placeIDs: [String]
    var walkers: Int
}

struct CityMapLife: Equatable, Sendable {
    static let mostWalkers = 600
    static let workingHours: ClosedRange<Int> = 7...18

    var crowds: [CityMapCrowd] = []
    var vans: [CityMapVan] = []

    @MainActor static var underLoad: Bool {
        let heat = ProcessInfo.processInfo.thermalState
        return MBMotionContext.shared.lowPower || heat == .serious || heat == .critical
    }

    static func make(_ e: GameEngine, places: [CityPlaceRead], hour: Int, quiet: Bool) -> CityMapLife {
        if quiet { return CityMapLife() }
        return CityMapLife(crowds: crowds(places, hour: hour), vans: vans(e, places: places, hour: hour))
    }

    static func crowds(_ places: [CityPlaceRead], hour: Int) -> [CityMapCrowd] {
        var homes: [String: [String]] = [:]
        var residents: [CityStreetHomes] = []
        for read in places where read.place.residents() > 0 {
            let street = "\(read.place.area.rawValue).\(read.place.block)"
            homes[street, default: []].append(read.id)
            residents.append(CityStreetHomes(street: street, residents: read.place.residents()))
        }
        let out: [String: Int] = CityStreetLife.walkers(residents, hour: hour)
        var found: [CityMapCrowd] = []
        var total = 0
        for street in out.keys.sorted() {
            guard total < mostWalkers, let count = out[street], let ids = homes[street] else { continue }
            let kept = min(count, mostWalkers - total)
            total += kept
            found.append(CityMapCrowd(placeIDs: ids.sorted(), walkers: kept))
        }
        return found
    }

    static func ownedVans(_ e: GameEngine, companyID: Int) -> Int {
        e.state.vehicles(of: companyID).filter { (vehicle: JSONValue) -> Bool in
            let kind: String? = e.data.catalog.tables.vehicles[vehicle["model"].string]?.kind
            return kind == "van" || kind == "truck"
        }.count
    }

    static func vans(_ e: GameEngine, places: [CityPlaceRead], hour: Int) -> [CityMapVan] {
        let built: [String] = places.filter { $0.place.floorM2 > 0 }.map(\.id).sorted()
        var trips: [CityTrip] = []
        var owned: [Int: Int] = [:]
        for read in places.sorted(by: { $0.id < $1.id }) where read.status == .mine {
            guard let ref = e.state.cityRecord(placeID: read.id)?.ref, let company = e.state.holdings.record(ref)?.usedBy, owned[company] == nil else { continue }
            let count = ownedVans(e, companyID: company)
            owned[company] = count
            for turn in 0..<min(count, CityServicesTuning.bundled.streets.vansPerCompany) where !built.isEmpty {
                let out = workingHours.contains(hour)
                let to = out ? built[CityHash.text("\(read.id).\(turn).\(e.state.week)") % built.count] : read.id
                trips.append(CityTrip(id: "\(company).\(turn)", companyID: company, purpose: .delivery, fromPlaceID: read.id, toPlaceID: to,
                                      startMinute: hour * 60 - turn * 7, minutes: 90))
            }
        }
        return CityStreetLife.vans(trips, owned: owned, minute: hour * 60 + 15).enumerated().map { found in
            CityMapVan(id: found.offset, placeID: found.element.trip.fromPlaceID, toPlaceID: found.element.trip.toPlaceID,
                       progressPercent: found.element.progressPercent)
        }
    }

    func people(_ placed: [String: CityMapItem]) -> [CityMapPerson] {
        var found: [CityMapPerson] = []
        for crowd in crowds {
            let items: [CityMapItem] = crowd.placeIDs.compactMap { placed[$0] }
            guard !items.isEmpty else { continue }
            for i in 0..<crowd.walkers {
                let item = items[i % items.count]
                let spread = CityMapMetrics.hash(i &* 31 &+ 7, Int(item.x * 100) &+ Int(item.y * 100) &* 13)
                found.append(CityMapPerson(x: item.x + item.side * Double(spread % 19) / 19, y: item.y + item.side + 0.12 + Double(spread / 19 % 7) / 30,
                                           coat: spread % 4))
            }
        }
        return found
    }
}
