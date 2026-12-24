import Foundation
import GameCore
import Businesses
import Finance
import Property

public struct HomeRepossession: Codable, Equatable, Sendable {
    public var buildingID: Int
    public var week: Int
    public var sent: Bool
}

public struct RepossessionRequest: Equatable, Sendable {
    public var buildingID: Int
    public var countryCode: String
    public var package: HomePackage?
    public var place: JSONValue?
}

extension GameState {
    func placeRecord(_ ref: AssetRef) -> JSONValue? {
        guard ref.kind == .plot || ref.kind == .building, let record = holdings.record(ref), record.owner == playerOwner else { return nil }
        return .object(["k": .string(ref.kind.rawValue), "d": .object(record.detail)])
    }

    var repossessionsAwaited: Double {
        homesRecord.repossessions.reduce(0) { total, waiting in
            let ref = AssetRef(kind: .building, id: waiting.buildingID)
            let value = (holdings.record(ref)?.securityValue ?? 0) * ForcedSale.priceShare
            let owed = loans.filter { $0.security == ref }.reduce(0) { $0 + $1.balance }
            return total + max(0, value - owed)
        }
    }

    mutating func endRepossession(_ buildingID: Int) {
        var record = homesRecord
        record.repossessions.removeAll { $0.buildingID == buildingID }
        homesRecord = record
    }

    @discardableResult
    mutating func receivePlace(_ package: JSONValue, saleID: String, serverID: Int = 0) -> AssetRef? {
        guard !homesRecord.online.contains(saleID), let kind = AssetKind(rawValue: package["k"].string), kind == .plot || kind == .building else { return nil }
        var detail = package["d"].object
        guard !detail.isEmpty else { return nil }
        var id = serverID
        if id <= 0 || holdings.contains(AssetRef(kind: kind, id: id)) { id = makeID() }
        let ref = AssetRef(kind: kind, id: id)
        if detail["id"] != nil { detail["id"] = .number(Double(ref.id)) }
        guard (try? holdings.add(HoldingRecord(ref: ref, owner: playerOwner, detail: detail))) != nil else { return nil }
        if let land = building(ref)?.plot ?? plot(ref) { addLandUsed(country: land.country, m2: land.sizeM2) }
        var record = homesRecord
        record.online = Array((record.online + [saleID]).suffix(200))
        homesRecord = record
        return ref
    }

    mutating func releasePlace(_ ref: AssetRef) {
        guard holdings.record(ref)?.owner == playerOwner else { return }
        let land = building(ref)?.plot ?? plot(ref)
        if ref.kind == .building { moveLotsToYard(from: ref) }
        _ = try? holdings.remove(ref)
        if let land { addLandUsed(country: land.country, m2: -land.sizeM2) }
        guard ref.kind == .building else { return }
        let key = HomeKey.building(ref.id)
        var record = homesRecord
        record.homes[key] = nil
        record.shown[key] = nil
        if record.main == key { record.main = nil }
        homesRecord = record
    }
}

public extension GameEngine {
    func placePackage(_ ref: AssetRef) -> JSONValue? { state.placeRecord(ref) }

    func placeCountryCode(_ ref: AssetRef) -> String { state.marketCountry(of: ref) }

    func placeCountryName(_ ref: AssetRef) -> String { data.countries[state.marketCountry(of: ref)]?.name ?? state.marketCountry(of: ref) }

    mutating func attachServerPlace(localID: Int, serverID: String) {
        update { s, _, _ in
            var mirror = s.serverGoodsMirror
            var places = mirror.places ?? [:]
            places[serverID] = localID
            mirror.places = places
            s.serverGoodsMirror = mirror
        }
    }

    mutating func setPublicAuctions(_ open: Bool) {
        guard (state.homesRecord.auctionsOpen ?? false) != open else { return }
        update { s, _, _ in
            var record = s.homesRecord
            record.auctionsOpen = open
            s.homesRecord = record
        }
    }

    func repossessionsToSend() -> [RepossessionRequest] {
        state.homesRecord.repossessions.filter { !$0.sent }.compactMap { waiting in
            let ref = AssetRef(kind: .building, id: waiting.buildingID)
            guard let building = state.building(ref) else { return nil }
            let package = home(buildingID: waiting.buildingID).flatMap { $0.designID.isEmpty ? nil : homePackage($0.id) }
            return RepossessionRequest(buildingID: waiting.buildingID, countryCode: building.plot.country, package: package, place: state.placeRecord(ref))
        }
    }

    mutating func noteRepossessionSent(_ buildingID: Int) {
        update { s, _, _ in
            var record = s.homesRecord
            if let i = record.repossessions.firstIndex(where: { $0.buildingID == buildingID }) { record.repossessions[i].sent = true }
            s.homesRecord = record
        }
    }

    mutating func sellRepossessionNow(_ buildingID: Int) {
        update { s, _, _ in ForcedSale.sellWaiting(&s, buildingID: buildingID) }
    }
}
