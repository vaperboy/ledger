import Foundation

extension GameState {
    public func premisesRecord(ofBusiness businessID: Int) -> HoldingRecord? {
        let places = holdings.used(by: businessID, kind: .building).filter { $0.detail[BuildingDetail.placeKind] != nil }
        return places.first { $0.detail[BuildingDetail.main]?.bool == true } ?? places.first { $0.detail[BuildingDetail.builtKind] == nil } ?? places.first
    }

    public func lease(on building: AssetRef) -> Lease? { leases.first { $0.building == building } }

    public func premises(ofBusiness businessID: Int) -> BusinessPremises {
        guard let r = premisesRecord(ofBusiness: businessID) else { return BusinessPremises() }
        return premises(of: r)
    }

    public func premises(of company: Company) -> BusinessPremises { premises(ofBusiness: company.id) }

    public func premises(of r: HoldingRecord) -> BusinessPremises {
        var p = BusinessPremises()
        let d = r.detail
        p.building = r.ref
        p.kind = d[BuildingDetail.placeKind]?.string
        p.squareMetres = d[BuildingDetail.squareMetres]?.double ?? 0
        p.owned = r.owner == playerOwner
        p.value = d[BuildingDetail.value]?.double ?? 0
        p.cost = d[BuildingDetail.cost]?.double ?? 0
        p.loanID = d[BuildingDetail.loan]?.int ?? 0
        p.deposit = d[BuildingDetail.deposit]?.double ?? 0
        p.location = d[BuildingDetail.location].flatMap { $0.isNull ? nil : $0.double }
        p.tierName = d[BuildingDetail.tierName]?.string ?? ""
        p.title = d[BuildingDetail.title]?.string ?? ""
        p.photoSlot = d[BuildingDetail.photoSlot].flatMap { $0.isNull ? nil : $0.int }
        p.receiptReference = d[BuildingDetail.receipt]?.string ?? ""
        p.receiptCompanyID = d[BuildingDetail.receiptCompany]?.int ?? 0
        p.housingAtValuation = d[BuildingDetail.housing]?.double ?? 0
        if let lease = lease(on: r.ref) {
            p.landlord = lease.landlord
            p.leaseID = lease.id
            p.monthlyRent = lease.monthlyRent
        }
        return p
    }

    public func buildingsHeld(by owner: OwnerRef) -> [HoldingRecord] { holdings.held(by: owner, kind: .building) }

    public func rentedPremisesOfPlayer() -> [HoldingRecord] {
        leases.filter { $0.tenant == playerOwner }.compactMap { holdings.record($0.building) }
    }
}
