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
        public var loanShare: Double = 1

        public init(index: Int, name: String, squareMetres: Double, rentFactor: Double, location: Double, landlord: String, building: AssetRef, title: String = "", photoSlot: Int = 0) {
            self.index = index; self.name = name; self.squareMetres = squareMetres; self.rentFactor = rentFactor; self.location = location
            self.landlord = landlord; self.building = building; self.title = title; self.photoSlot = photoSlot
        }
    }

    static let listingsShown = 5

    public static func listing(_ record: HoldingRecord, index: Int, countries: CountryBook) -> Listing {
        let d = record.detail
        var found = Listing(index: index, name: d[BuildingDetail.tierName]?.string ?? "", squareMetres: d[BuildingDetail.squareMetres]?.double ?? 0,
                       rentFactor: d["rf"]?.double ?? 1, location: d[BuildingDetail.location]?.double ?? 1,
                       landlord: ComputerLandlords.shownName(record.owner, role: .land, countries: countries), building: record.ref,
                       title: d[BuildingDetail.title]?.string ?? "", photoSlot: d[BuildingDetail.photoSlot]?.int ?? 0)
        found.loanShare = d["aloan"]?.double ?? 1
        return found
    }

    public static func offeredBuildings(for co: Company, _ bd: Trade, _ w: World) -> [HoldingRecord] {
        guard let kind = PremisesExtras.wantedPlaceKind(bd) else { return [] }
        return ComputerLandlords.offers(w.state, cityID: co.cityID, countryCode: co.countryCode, kind: kind,
                                        wantedSquareMetres: PremisesExtras.wantedPremisesSquareMetres(w.state, co, bd), tables: w.catalog.tables, country: w.country(co))
            .prefix(listingsShown).map { $0 }
    }

    public static func locationListings(for co: Company, cityID: String, _ bd: Trade, _ w: World) -> [Listing] {
        var probe = co
        probe.cityID = cityID
        return listings(for: probe, bd, w)
    }

    public static func listings(for co: Company, _ bd: Trade, _ w: World) -> [Listing] {
        offeredBuildings(for: co, bd, w).enumerated().map { listing($1, index: $0, countries: w.countries) }
    }
}
