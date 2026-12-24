import Foundation
import GameCore
import Businesses
import Countries
import Property

public struct CityZoneMove: Equatable, Sendable {
    public var reason: String
    public var from: String
    public var suggested: String?
}

extension GameState {
    private func zoneMoveWish(_ record: HoldingRecord, data: GameData) -> (wish: CityWish, from: CityPlace, reason: String)? {
        guard record.detail[BuildingDetail.cityMoved] == nil, !isUnderContract(record.ref),
              let id = record.detail[BuildingDetail.cityPlace]?.string, let wish = cityWish(for: record, data: data),
              let from = CityLayout.place(id: id, city: wish.profile),
              let reason = zoneMoveRefusal(record, at: from, profile: wish.profile) else { return nil }
        return (wish, from, reason)
    }

    private func zoneMoveRefusal(_ record: HoldingRecord, at place: CityPlace, profile: CityProfile) -> String? {
        let country = profile.countryCode, city = profile.cityID
        if let trade = record.usedBy.flatMap({ company($0)?.type }) {
            return CityZones.refusal(trade: trade, at: place, country: country, city: city)
        }
        guard let built = record.detail[BuiltDetail.kind].flatMap({ BuildingKind(rawValue: $0.string) }),
              let category = CityZones.category(built) else { return nil }
        return CityZones.refusal(category, at: place, country: country, city: city)
    }

    private func zoneMoveFits(_ place: CityPlace, record: HoldingRecord, wish: CityWish) -> Bool {
        !place.role.heldByState && wish.kinds.contains(place.kind) && cityRecord(placeID: place.id) == nil
            && zoneMoveRefusal(record, at: place, profile: wish.profile) == nil
    }

    public func cityZoneMove(of ref: AssetRef, data: GameData) -> CityZoneMove? {
        guard let record = holdings.record(ref), let found = zoneMoveWish(record, data: data) else { return nil }
        var layouts: [String: [CityPlace]] = [:]
        var taken = Set(cityRecords().compactMap { $0.detail[BuildingDetail.cityPlace]?.string })
        var suggested: String?
        for _ in 0..<40 {
            guard let next = Self.freePlace(found.wish, taken: taken, layouts: &layouts) else { break }
            if zoneMoveFits(next, record: record, wish: found.wish) {
                suggested = next.id
                break
            }
            taken.insert(next.id)
        }
        return CityZoneMove(reason: found.reason, from: found.from.id, suggested: suggested)
    }

    mutating func moveOutOfWrongZone(_ ref: AssetRef, to placeID: String, data: GameData) -> Bool {
        guard let record = holdings.record(ref), let found = zoneMoveWish(record, data: data),
              let to = CityLayout.place(id: placeID, city: found.wish.profile), zoneMoveFits(to, record: record, wish: found.wish) else { return false }
        setBuildingDetail(ref, BuildingDetail.cityPlace, .string(to.id))
        setBuildingDetail(ref, BuildingDetail.cityMoved, .bool(true))
        return true
    }
}

public extension GameEngine {
    func cityZoneMove(of ref: AssetRef) -> CityZoneMove? { state.cityZoneMove(of: ref, data: data) }

    @discardableResult
    mutating func moveOutOfWrongZone(_ ref: AssetRef, to placeID: String) -> Bool {
        var moved = false
        update { s, d, _ in moved = s.moveOutOfWrongZone(ref, to: placeID, data: d) }
        return moved
    }
}
