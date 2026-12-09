import Foundation
@testable import GameCore

extension GameState {
    @discardableResult
    mutating func arrangePremises(businessID: Int, kind: String = "office", squareMetres: Double, owned: Bool = false, monthlyRent: Double = 0, value: Double = 0) -> AssetRef {
        stopUsingBuilding(ofBusiness: businessID)
        let ref = AssetRef(kind: .building, id: (1 << 51) + businessID)
        if holdings.contains(ref) { _ = try? holdings.remove(ref) }
        endLease(on: ref)
        var detail: [String: JSONValue] = [BuildingDetail.placeKind: .string(kind), BuildingDetail.squareMetres: .number(squareMetres)]
        if value > 0 { detail[BuildingDetail.value] = .number(value) }
        let landlord = OwnerRef.player("cp-test-1")
        try? holdings.add(HoldingRecord(ref: ref, owner: owned ? playerOwner : landlord, usedBy: businessID, detail: detail))
        if !owned { startLease(on: ref, tenant: playerOwner, monthlyRent: monthlyRent, termMonths: 12) }
        return ref
    }

    mutating func growPremises(businessID: Int, toSquareMetres squareMetres: Double) {
        if premisesRecord(ofBusiness: businessID) == nil {
            arrangePremises(businessID: businessID, squareMetres: squareMetres, owned: true)
        } else {
            setPremisesSquareMetres(squareMetres, ofBusiness: businessID)
        }
    }
}
