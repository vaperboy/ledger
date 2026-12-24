import Foundation

extension GameState {
    public func locationRecords(ofBusiness businessID: Int) -> [HoldingRecord] {
        holdings.used(by: businessID, kind: .building).filter { $0.detail[BuildingDetail.placeKind] != nil }
    }

    public func locations(ofBusiness businessID: Int) -> [BusinessPremises] {
        locationRecords(ofBusiness: businessID).map { premises(of: $0) }
    }

    public func locationCount(ofBusiness businessID: Int) -> Int { locationRecords(ofBusiness: businessID).count }

    public func totalSquareMetres(ofBusiness businessID: Int) -> Double {
        locations(ofBusiness: businessID).reduce(0) { $0 + $1.squareMetres }
    }

    public func totalWeeklyRent(ofBusiness businessID: Int) -> Double {
        locations(ofBusiness: businessID).reduce(0) { $0 + $1.weeklyRent }
    }

    public func totalWeeklyRent(of company: Company) -> Double { totalWeeklyRent(ofBusiness: company.id) }

    public func cityID(ofBuilding record: HoldingRecord, fallback: String) -> String {
        record.detail[BuildingDetail.city]?.string ?? fallback
    }

    public func countryCode(ofBuilding record: HoldingRecord, fallback: String) -> String {
        record.detail[BuildingDetail.country]?.string ?? fallback
    }

    @discardableResult
    public mutating func addLocation(_ ref: AssetRef, toBusiness businessID: Int) -> Bool {
        guard holdings.contains(ref) else { return false }
        try? holdings.assign(ref, toBusiness: businessID)
        return true
    }

    public mutating func releaseLocation(_ ref: AssetRef) {
        guard let r = holdings.record(ref), let businessID = r.usedBy else { return }
        for contract in staffContractRecords(ofBusiness: businessID) where contract.detail["loc"]?.int == ref.id {
            var d = contract.detail
            d["loc"] = nil
            d["own"] = nil
            try? holdings.setDetail(contract.ref, d)
        }
        if r.owner != playerOwner { endLease(on: ref) }
        setBuildingDetail(ref, BuildingDetail.main, nil)
        setBuildingDetail(ref, BuildingDetail.fitReady, nil)
        setBuildingDetail(ref, BuildingDetail.movingIn, nil)
        try? holdings.unassign(ref)
        refreshFlagship(ofBusiness: businessID)
    }

    public mutating func ensureMainLocation(ofBusiness businessID: Int) {
        var places = locationRecords(ofBusiness: businessID)
        if !places.contains(where: { $0.detail[BuildingDetail.fitReady] == nil }),
           let oldest = places.filter({ $0.detail[BuildingDetail.movingIn] == nil }).min(by: { ($0.detail[BuildingDetail.fitReady]?.int ?? 0, $0.ref.id) < ($1.detail[BuildingDetail.fitReady]?.int ?? 0, $1.ref.id) }) {
            setBuildingDetail(oldest.ref, BuildingDetail.fitReady, nil)
            places = locationRecords(ofBusiness: businessID)
        }
        guard !places.isEmpty, !places.contains(where: { $0.detail[BuildingDetail.main]?.bool == true }) else { return }
        guard let chosen = places.first(where: { $0.detail[BuildingDetail.fitReady] == nil && $0.detail[BuildingDetail.builtKind] == nil })
                ?? places.first(where: { $0.detail[BuildingDetail.fitReady] == nil }) else { return }
        setBuildingDetail(chosen.ref, BuildingDetail.main, .bool(true))
    }

    public mutating func refreshFlagship(ofBusiness businessID: Int) {
        ensureMainLocation(ofBusiness: businessID)
        guard let ci = companyIndex(businessID), let first = premisesRecord(ofBusiness: businessID) else { return }
        if let city = first.detail[BuildingDetail.city]?.string { companies[ci].cityID = city }
        if let country = first.detail[BuildingDetail.country]?.string { companies[ci].countryCode = country }
    }
}
