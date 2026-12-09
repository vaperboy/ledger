import Foundation
import GameCore
import Finance

extension BusinessLocations {
    public enum CloseRefusal: Error, Equatable, Sendable {
        case lastLocation
        case notALocation

        public var text: String {
            switch self {
            case .lastLocation: return "This is the only location. Close or sell the business itself."
            case .notALocation: return "That building is not a location of this business."
            }
        }
    }

    public struct ClosurePlan: Equatable, Sendable {
        public var building: AssetRef
        public var leaseExit: Double
        public var depositBack: Double
        public var premisesSale: Double
        public var mortgageRepaid: Double
        public var staffMovedToBusiness: Int
        public var net: Double { depositBack + premisesSale - mortgageRepaid - leaseExit }
    }

    public static func closurePlan(_ s: GameState, businessID: Int, building: AssetRef) -> Result<ClosurePlan, CloseRefusal> {
        let records = s.locationRecords(ofBusiness: businessID)
        guard records.contains(where: { $0.ref == building }) else { return .failure(.notALocation) }
        guard records.count >= 2 else { return .failure(.lastLocation) }
        guard let record = s.holdings.record(building) else { return .failure(.notALocation) }
        let p = s.premises(of: record)
        let debt = p.owned ? s.loans.first { $0.id == p.loanID }?.balance ?? 0 : 0
        return .success(ClosurePlan(building: building,
                                    leaseExit: p.isRented ? PremisesLease.exitCost(s, businessID: businessID, building: building) : 0,
                                    depositBack: p.isRented ? p.deposit : 0,
                                    premisesSale: p.owned ? jsRound(p.value * 0.95) : 0,
                                    mortgageRepaid: debt,
                                    staffMovedToBusiness: s.staff(ofBusiness: businessID, atBuilding: building).count))
    }

    public static func close(_ s: inout GameState, businessID: Int, building: AssetRef) -> Result<ClosurePlan, CloseRefusal> {
        let plan: ClosurePlan
        switch closurePlan(s, businessID: businessID, building: building) {
        case .failure(let r): return .failure(r)
        case .success(let p): plan = p
        }
        guard let record = s.holdings.record(building), let ci = s.companyIndex(businessID) else { return .failure(.notALocation) }
        let p = s.premises(of: record)
        if plan.leaseExit > 0 { Payments.companyPays(&s, companyID: businessID, amount: plan.leaseExit, category: "rent", label: "Lease given up (notice period)") }
        if plan.depositBack > 0 { Payments.companyReceives(&s, companyID: businessID, amount: plan.depositBack, category: nil, label: "Lease deposit returned") }
        if p.owned {
            let proceeds = plan.premisesSale - plan.mortgageRepaid
            s.loans.removeAll { $0.id == p.loanID }
            if proceeds > 0 { Payments.companyReceives(&s, companyID: businessID, amount: proceeds, category: nil, label: "Premises sold") }
            if proceeds < 0 { Payments.companyPays(&s, companyID: businessID, amount: -proceeds, category: nil, label: "Mortgage shortfall") }
            if p.value > plan.premisesSale { Payments.book(&s, companyID: businessID, category: "loss", amount: p.value - plan.premisesSale) }
        }
        let remaining = s.locationCount(ofBusiness: businessID)
        let countryCode = s.companies[ci].countryCode
        s.setBuildingDetail(building, BuildingDetail.deposit, nil)
        s.releaseLocation(building)
        if p.owned { ComputerLandlords.takeOver(&s, building: building, countryCode: s.countryCode(ofBuilding: record, fallback: countryCode)) }
        writeOffFitOut(&s, businessID: businessID, locationsBefore: remaining)
        s.note("A location of \(s.companies[ci].name) was closed. \(plan.staffMovedToBusiness) staff now work for the business as a whole.", tone: "n", companyID: businessID)
        return .success(plan)
    }

    static func writeOffFitOut(_ s: inout GameState, businessID: Int, locationsBefore n: Int) {
        var eq = s.equipmentRecords(of: businessID)
        let fit = eq["fit"]
        guard !fit.isNull, n > 0 else { return }
        let share = fit["bv"].double / Double(n)
        guard share > 0 else { return }
        var f = fit
        f["bv"] = .number(fit["bv"].double - share)
        f["cost"] = .number(fit["cost"].double - fit["cost"].double / Double(n))
        f["n"] = .number(max(1, fit["n"].double - 1))
        eq["fit"] = f
        s.setEquipmentRecords(eq, for: businessID)
        Payments.book(&s, companyID: businessID, category: "loss", amount: share)
    }
}
