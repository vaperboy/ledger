import Foundation
import GameCore
import Businesses

public extension GameEngine {
    func oneName() -> OneName.State? { OneName.state(state, data: data) }

    func oneNameOffer(companyID: Int) -> OneName.Offer? { OneName.offer(state, companyID: companyID, data: data) }

    @discardableResult
    mutating func putUnderOneName(companyID: Int) -> RenameResult {
        guard let now = oneName(), let offer = oneNameOffer(companyID: companyID), let co = state.company(companyID) else { return .unknown }
        let result = renameCompany(companyID: companyID, to: offer.newName)
        if result == .ok { update { s, _, _ in OneName.joined(&s, companyID: companyID, leadID: now.leadID, oldName: co.name, awareness: co.awareness) } }
        return result
    }

    @discardableResult
    mutating func leaveOneName(companyID: Int) -> RenameResult {
        guard let old = OneName.oldName(state, companyID: companyID) else { return .unknown }
        let result = renameCompany(companyID: companyID, to: old, skipCooldown: true)
        if result == .ok { update { s, _, _ in OneName.left(&s, companyID: companyID) } }
        return result
    }
}
