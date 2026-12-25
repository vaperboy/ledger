import Foundation

extension GameState {
    public mutating func setBuildingDetail(_ ref: AssetRef, _ key: String, _ value: JSONValue?) {
        guard let r = holdings.record(ref) else { return }
        var d = r.detail
        d[key] = value
        try? holdings.setDetail(ref, d)
    }

    public mutating func addBuildingSpend(_ ref: AssetRef, _ amount: Double) {
        guard amount > 0, let r = holdings.record(ref) else { return }
        setBuildingDetail(ref, BuildingDetail.spent, .number((r.detail[BuildingDetail.spent]?.double ?? 0) + amount))
    }

    public mutating func setPremisesSquareMetres(_ squareMetres: Double, ofBusiness businessID: Int) {
        guard let r = premisesRecord(ofBusiness: businessID) else { return }
        setBuildingDetail(r.ref, BuildingDetail.squareMetres, .number(squareMetres))
    }

    public mutating func setPremisesValue(_ value: Double, ofBusiness businessID: Int) {
        guard let r = premisesRecord(ofBusiness: businessID) else { return }
        setBuildingDetail(r.ref, BuildingDetail.value, .number(value))
    }

    @discardableResult
    public mutating func useBuilding(_ ref: AssetRef, forBusiness businessID: Int) -> Bool {
        guard holdings.contains(ref) else { return false }
        if let current = premisesRecord(ofBusiness: businessID), current.ref != ref { try? holdings.unassign(current.ref) }
        try? holdings.assign(ref, toBusiness: businessID)
        return true
    }

    public mutating func stopUsingBuilding(_ ref: AssetRef) {
        try? holdings.unassign(ref)
    }

    public mutating func stopUsingBuilding(ofBusiness businessID: Int) {
        guard let r = premisesRecord(ofBusiness: businessID) else { return }
        try? holdings.unassign(r.ref)
    }

    public mutating func startLease(on building: AssetRef, tenant: OwnerRef, monthlyRent: Double, termMonths: Int) {
        guard let r = holdings.record(building) else { return }
        leases.removeAll { $0.building == building }
        let today = week * 7 + day
        leases.append(Lease(id: building.id, building: building, landlord: r.owner, tenant: tenant, monthlyRent: monthlyRent, termMonths: termMonths,
                            startDay: today, nextRentDueDay: today + MarketCalendar.monthDays))
    }

    public mutating func endLease(on building: AssetRef) {
        leases.removeAll { $0.building == building }
    }

    public mutating func replaceLease(_ lease: Lease) {
        guard let i = leases.firstIndex(where: { $0.id == lease.id }) else { return }
        leases[i] = lease
    }

    public mutating func releasePremises(ofBusiness businessID: Int) {
        guard let r = premisesRecord(ofBusiness: businessID) else { return }
        if r.owner != playerOwner { endLease(on: r.ref) }
        try? holdings.unassign(r.ref)
    }

    public mutating func idleOwnedBuildings(of businessID: Int) {
        for r in holdings.used(by: businessID, kind: .building) where r.owner == playerOwner { try? holdings.unassign(r.ref) }
    }

    public mutating func endLeasedBuildings(of businessID: Int) {
        for r in holdings.used(by: businessID, kind: .building) where r.owner != playerOwner {
            endLease(on: r.ref)
            setBuildingDetail(r.ref, BuildingDetail.deposit, nil)
            try? holdings.unassign(r.ref)
        }
    }

    public mutating func removeOwnedBuildings(of businessID: Int) {
        for r in holdings.used(by: businessID, kind: .building) where r.owner == playerOwner {
            if isUnderContract(r.ref) {
                try? holdings.unassign(r.ref)
                continue
            }
            for i in loans.indices where loans[i].security == r.ref { loans[i].security = nil }
            _ = try? holdings.remove(r.ref)
        }
    }

    public func ownedBuildingValue(ofBusiness businessID: Int) -> Double {
        holdings.used(by: businessID, kind: .building).filter { $0.owner == playerOwner }
            .reduce(0) { $0 + ($1.detail[BuildingDetail.value]?.double ?? $1.detail["val"]?.double ?? 0) }
    }
}
