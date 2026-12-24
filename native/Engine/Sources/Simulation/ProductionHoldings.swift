import Foundation
import GameCore
import Businesses
import Production

extension GameState {
    mutating func store(machines: [ProductionMachine], catalogue: ProductionCatalogue) {
        for machine in machines {
            let ref = AssetRef(kind: .equipment, id: machine.id)
            setBuildingDetail(ref, ProductionMachineDetail.condition, .number(machine.condition))
            let paid = holdings.record(ref)?.detail[ProductionMachineDetail.paid]?.double ?? catalogue.machineSpec(machine.kind)?.purchasePrice ?? 0
            setBuildingDetail(ref, ProductionMachineDetail.value, .number(paid * machine.condition))
        }
    }

    mutating func assignWorker(personID: Int, business: Int, lineID: Int?) -> Bool {
        guard var member = staff(ofBusiness: business).first(where: { $0.id == personID }) else { return false }
        if let lineID { member.set(ProductionWorkerDetail.line, lineID) } else { member.raw[ProductionWorkerDetail.line] = nil }
        hireStaff(member, intoBusiness: business)
        return true
    }
}
