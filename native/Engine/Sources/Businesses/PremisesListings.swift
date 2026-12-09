import Foundation
import GameCore
import Countries

extension CompanySetup {
    public struct Listing: Equatable, Identifiable, Sendable {
        public var id: Int { index }
        public var index: Int
        public var name: String
        public var squareMetres: Double
        public var rentFactor: Double
        public var location: Double
        public var landlord: String
        public var building: AssetRef
        public var title: String
        public var photoSlot: Int

        public init(index: Int, name: String, squareMetres: Double, rentFactor: Double, location: Double, landlord: String, building: AssetRef, title: String = "", photoSlot: Int = 0) {
            self.index = index; self.name = name; self.squareMetres = squareMetres; self.rentFactor = rentFactor; self.location = location
            self.landlord = landlord; self.building = building; self.title = title; self.photoSlot = photoSlot
        }
    }

    static let listingsShown = 5

    public static func listing(_ record: HoldingRecord, index: Int, countries: CountryBook) -> Listing {
        let d = record.detail
        return Listing(index: index, name: d[BuildingDetail.tierName]?.string ?? "", squareMetres: d[BuildingDetail.squareMetres]?.double ?? 0,
                       rentFactor: d["rf"]?.double ?? 1, location: d[BuildingDetail.location]?.double ?? 1,
                       landlord: ComputerLandlords.displayName(record.owner, countries: countries), building: record.ref,
                       title: d[BuildingDetail.title]?.string ?? "", photoSlot: d[BuildingDetail.photoSlot]?.int ?? 0)
    }

    public static func listings(for co: Company, _ bd: Trade, _ w: World) -> [Listing] {
        guard let kind = PremisesExtras.wantedPlaceKind(bd) else { return [] }
        let want = PremisesExtras.wantedPremisesSquareMetres(w.state, co, bd)
        func size(_ r: HoldingRecord) -> Double { max(1, r.detail[BuildingDetail.squareMetres]?.double ?? 1) }
        let nearest = ComputerLandlords.idle(w.state, cityID: co.cityID, countryCode: co.countryCode, kind: kind)
            .sorted { (abs(log(size($0) / want)), $0.ref.id) < (abs(log(size($1) / want)), $1.ref.id) }
            .prefix(listingsShown)
            .sorted { (size($0), $0.ref.id) < (size($1), $1.ref.id) }
        return nearest.enumerated().map { listing($1, index: $0, countries: w.countries) }
    }
}
