import Foundation
import GameCore
import Businesses
import Finance
import Countries
import Property

public struct CityTenancy: Codable, Equatable, Sendable, Identifiable {
    public var placeID: String
    public var unit: Int
    public var companyKey: String
    public var name: String
    public var owner: String?
    public var address: String
    public var country: String
    public var city: String
    public var m2: Int
    public var rent: Int
    public var arrears: Int
    public var occupied: Int
    public var anchored: Bool

    public init(placeID: String, unit: Int, companyKey: String, name: String, owner: String? = nil, address: String, country: String, city: String,
                m2: Int, rent: Int, arrears: Int = 0, occupied: Int = 1, anchored: Bool = false) {
        self.placeID = placeID
        self.unit = unit
        self.companyKey = companyKey
        self.name = name
        self.owner = owner
        self.address = address
        self.country = country
        self.city = city
        self.m2 = m2
        self.rent = rent
        self.arrears = arrears
        self.occupied = occupied
        self.anchored = anchored
    }

    public var id: String { "\(placeID).\(unit)" }
    public var isAnchor: Bool { unit == 0 }
    public var footfallMille: Int { CityCentre.footfallMille(occupied: occupied, anchored: anchored, isAnchor: isAnchor) }
}

extension GameState {
    func centreRecords(ofBusiness businessID: Int) -> [HoldingRecord] {
        holdings.records.filter { $0.ref.kind == .building && $0.detail[BuildingDetail.centre] != nil && $0.detail[CentreDetail.company]?.int == businessID }
    }

    mutating func leaveCentre(_ record: HoldingRecord) {
        if record.usedBy != nil { releaseLocation(record.ref) }
        _ = try? holdings.remove(record.ref)
    }

    mutating func moveIntoCentre(_ tenancy: CityTenancy, companyID: Int, data: GameData) {
        guard let company = company(companyID), let trade = data.catalog[company.type] else { return }
        let id = makeID()
        let ref = AssetRef(kind: .building, id: id)
        let title = tenancy.name + ", " + tenancy.address
        let detail: [String: JSONValue] = [
            BuildingDetail.centre: .string(tenancy.placeID), CentreDetail.company: .number(Double(companyID)),
            BuildingDetail.placeKind: .string(PlaceMarket.placeKind(company, trade) ?? "shop"), BuildingDetail.squareMetres: .number(Double(tenancy.m2)),
            BuildingDetail.city: .string(tenancy.city), BuildingDetail.country: .string(tenancy.country), BuildingDetail.title: .string(title),
            BuildingDetail.tierName: .string(tenancy.name)]
        guard (try? holdings.add(HoldingRecord(ref: ref, owner: .player("city"), detail: detail))) != nil else { return }
        if let old = premisesRecord(ofBusiness: companyID), old.owner != playerOwner {
            let deposit = old.detail[BuildingDetail.deposit]?.double ?? 0
            if deposit > 0 {
                Payments.companyReceives(&self, companyID: companyID, amount: deposit, category: nil, label: "Lease deposit returned")
                setBuildingDetail(old.ref, BuildingDetail.deposit, nil)
            }
            releaseLocation(old.ref)
        }
        useBuilding(ref, forBusiness: companyID)
        setBuildingDetail(ref, BuildingDetail.main, .bool(true))
        refreshFlagship(ofBusiness: companyID)
    }

    mutating func syncCentres(_ tenancies: [CityTenancy], data: GameData) {
        for index in companies.indices {
            let id = companies[index].id
            let held = tenancies.first { $0.companyKey == "own.\(id)" }
            for record in centreRecords(ofBusiness: id) where record.detail[BuildingDetail.centre]?.string != held?.placeID {
                leaveCentre(record)
            }
            if let held {
                if centreRecords(ofBusiness: id).isEmpty { moveIntoCentre(held, companyID: id, data: data) }
                companies[index].set(CompanyKey.cityCentre, .number(Double(held.footfallMille)))
            } else if !companies[index].value(CompanyKey.cityCentre).isNull {
                companies[index].set(CompanyKey.cityCentre, JSONValue.null)
            }
        }
    }
}

enum CentreDetail {
    static let company = "ctrco"
}

public extension GameEngine {
    mutating func syncCityTenancies(_ tenancies: [CityTenancy]) {
        update { s, d, _ in s.syncCentres(tenancies, data: d) }
    }

    func cityCentreCompanies(country: String) -> [Company] {
        state.companies.filter { $0.status.isLive && $0.countryCode == country }
    }
}
