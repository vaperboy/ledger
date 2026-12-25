import Foundation
import GameCore
import Businesses

public struct CompanyGaps: Equatable, Sendable {
    public var requiredLicences: [String] = []
    public var extraLicences: [String] = []
    public var requiredEquipment: [String] = []
    public var extraEquipment: [String] = []
}

public extension GameEngine {
    func companyGaps(companyID: Int) -> CompanyGaps {
        guard let co = state.company(companyID), co.status == .open else { return CompanyGaps() }
        var gaps = CompanyGaps()
        for line in licences(companyID: companyID) where line.form.status != "ok" {
            if line.required { gaps.requiredLicences.append(line.form.name) } else { gaps.extraLicences.append(line.form.name) }
        }
        let relevance = equipmentRelevance(companyID: companyID)
        for n in equipmentNeeds(companyID: companyID) where n.ofTrade && n.need > 0 && n.have < n.need {
            guard n.isVehicle ? relevance.vehicles : n.isSoftware ? relevance.software : relevance.machines else { continue }
            if n.essential { gaps.requiredEquipment.append(n.name) } else { gaps.extraEquipment.append(n.name) }
        }
        return gaps
    }
}
