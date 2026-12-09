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
            try? holdings.setDetail(contract.ref, d)
        }
        if r.owner != playerOwner { endLease(on: ref) }
        try? holdings.unassign(ref)
        refreshFlagship(ofBusiness: businessID)
    }

    public mutating func refreshFlagship(ofBusiness businessID: Int) {
        guard let ci = companyIndex(businessID), let first = locationRecords(ofBusiness: businessID).first else { return }
        if let city = first.detail[BuildingDetail.city]?.string { companies[ci].cityID = city }
        if let country = first.detail[BuildingDetail.country]?.string { companies[ci].countryCode = country }
    }
}
