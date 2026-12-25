import Foundation
import Property

public struct CityZoneRoom: Equatable, Sendable, Identifiable {
    public var area: CityArea
    public var zoneName: String
    public var freePlots: Int
    public var freeToRent: Int
    public var places: Int
    public var streetsToCome: Int

    public var id: Int { area.rawValue }
}

public struct CityGrowthRead: Equatable, Sendable {
    public var percentTaken: Int
    public var streetsToCome: Int
    public var borderReached: Bool
    public var zones: [CityZoneRoom]
}

public struct CityCountryRead: Decodable, Equatable, Sendable {
    public struct Next: Decodable, Equatable, Sendable {
        public var city: String
        public var opensAt: Double

        public var opens: Date { Date(timeIntervalSince1970: opensAt) }
    }

    public struct Town: Decodable, Equatable, Sendable {
        public var city: String
        public var open: Bool
        public var occupancy: Int?
    }

    public var country: String
    public var next: Next?
    public var cities: [Town]
}

public extension CityMapRead {
    var growth: CityGrowthRead {
        let zones = areas.map { area -> CityZoneRoom in
            let here = places.filter { $0.place.area == area.area }
            let perStreet = max(1, CityLayout.blocksPerCycle(area.area))
            return CityZoneRoom(area: area.area, zoneName: area.zoneName,
                                freePlots: here.filter { $0.status == .free && $0.role == .plot }.count,
                                freeToRent: here.filter { $0.status == .free && $0.role == .ready }.count,
                                places: here.count,
                                streetsToCome: (max(0, area.borderBlocks - area.openBlocks) + perStreet - 1) / perStreet)
        }
        let taken = places.filter { $0.role.used || $0.status != .free }.count
        let streets = zones.reduce(0) { $0 + $1.streetsToCome }
        return CityGrowthRead(percentTaken: places.isEmpty ? 0 : taken * 100 / places.count, streetsToCome: streets, borderReached: !areas.isEmpty && streets == 0, zones: zones)
    }
}
