import Foundation
import GameCore
import Businesses
import Countries
import Property

public enum CityUseHold: Equatable, Sendable {
    case notOwned
    case business(Int)
    case leased
    case inUse
    case listed
    case contract
    case underWay
}

public struct CityUseWork: Equatable, Sendable {
    public var placeID: String
    public var kind: BuildingKind
    public var readyAt: Double
}

enum CityUseDetail {
    static let kind = "uk"
    static let ready = "ur"
    static let cost = "uc"
}

extension GameState {
    func cityUseWork(of record: HoldingRecord) -> CityUseWork? {
        guard let place = record.detail[BuildingDetail.cityPlace]?.string, let ready = record.detail[CityUseDetail.ready]?.double,
              let kind = record.detail[CityUseDetail.kind].flatMap({ BuildingKind(rawValue: $0.string) }) else { return nil }
        return CityUseWork(placeID: place, kind: kind, readyAt: ready)
    }

    func currentCityKind(of record: HoldingRecord) -> BuildingKind? {
        record.detail[BuiltDetail.kind].flatMap { BuildingKind(rawValue: $0.string) }
    }

    mutating func finishCityUse(_ work: CityUseWork, data: GameData) {
        guard let record = cityRecord(placeID: work.placeID), record.ref.kind == .building, record.owner == playerOwner, record.usedBy == nil else { return }
        let cost = record.detail[CityUseDetail.cost]?.double ?? 0
        let held = record.detail[BuildingDetail.value]?.double ?? 0
        var changed: Building
        if let existing = building(record) {
            changed = existing
            changed.kind = work.kind
            changed.luxury = 1
            changed.extraRooms = 0
            changed.buildCost = existing.buildCost + cost
        } else {
            guard let profile = cityProfile(of: record, data: data), let place = CityLayout.place(id: work.placeID, city: profile) else { return }
            ensureDistricts(country: profile.countryCode, city: profile.cityID)
            let district = place.area.district()
            var plot = Plot(id: record.ref.id, country: profile.countryCode, city: profile.cityID, district: district, sizeM2: Double(place.landM2),
                            price: held, districtIndexAtPricing: districtIndex(country: profile.countryCode, city: profile.cityID, name: district))
            plot.zoned = true
            changed = Building(id: record.ref.id, owner: playerOwner, kind: work.kind, plot: plot, floors: max(1, place.floors), buildCost: held + cost)
            addLandUsed(country: plot.country, m2: plot.sizeM2)
        }
        changed.use = .empty
        let title = record.detail[BuildingDetail.title]
        writeBuilding(changed, value: held + cost)
        for key in [CityUseDetail.kind, CityUseDetail.ready, CityUseDetail.cost] { setBuildingDetail(record.ref, key, nil) }
        if let title { setBuildingDetail(record.ref, BuildingDetail.title, title) }
    }
}

public extension GameEngine {
    func cityUseWork(placeID: String) -> CityUseWork? { state.cityRecord(placeID: placeID).flatMap { state.cityUseWork(of: $0) } }

    func cityPlaceID(ofCompany id: Int) -> String? {
        state.cityRecords().first { $0.usedBy == id }?.detail[BuildingDetail.cityPlace]?.string
    }

    func cityUseKind(placeID: String) -> BuildingKind? { state.cityRecord(placeID: placeID).flatMap { state.currentCityKind(of: $0) } }

    func cityUseHold(placeID: String) -> CityUseHold? {
        guard let record = state.cityRecord(placeID: placeID), record.ref.kind == .building, record.owner == state.playerOwner else { return .notOwned }
        if let company = record.usedBy { return .business(company) }
        if state.lease(on: record.ref) != nil { return .leased }
        if let building = state.building(record), !building.isEmpty { return .inUse }
        if state.marketWorld.market.isListed(record.ref) { return .listed }
        if state.isUnderContract(record.ref) { return .contract }
        if state.cityUseWork(of: record) != nil { return .underWay }
        return nil
    }

    func cityUseBlock(placeID: String) -> String? {
        guard let hold = cityUseHold(placeID: placeID) else { return nil }
        switch hold {
        case .notOwned: return "You need to own a building here."
        case .business(let id): return "\(state.company(id)?.name ?? "A business") is using it. Move it out first."
        case .leased: return "It is let. End the lease first."
        case .inUse: return "Someone is using it. Empty it first."
        case .listed: return "Take it off the market first."
        case .contract: return "Work is under contract here."
        case .underWay: return "The work is already under way."
        }
    }

    @discardableResult
    mutating func beginCityUseChange(placeID: String, kind: BuildingKind, cost: Double, readyAt: Double) -> Bool {
        guard cityUseBlock(placeID: placeID) == nil, cost.isFinite, cost >= 0, readyAt.isFinite, let ref = state.cityRecord(placeID: placeID)?.ref else { return false }
        update { s, _, _ in
            s.setBuildingDetail(ref, CityUseDetail.kind, .string(kind.rawValue))
            s.setBuildingDetail(ref, CityUseDetail.ready, .number(readyAt))
            s.setBuildingDetail(ref, CityUseDetail.cost, .number(cost))
        }
        return true
    }

    func dueCityUseChanges(now: Double) -> [CityUseWork] {
        state.cityRecords().compactMap { state.cityUseWork(of: $0) }.filter { $0.readyAt <= now }
    }

    mutating func finishCityUseChanges(now: Double) {
        let due = dueCityUseChanges(now: now)
        guard !due.isEmpty else { return }
        update { s, d, _ in for work in due { s.finishCityUse(work, data: d) } }
    }
}
