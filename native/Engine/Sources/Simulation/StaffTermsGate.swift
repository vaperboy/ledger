import Foundation
import GameCore
import Businesses

public extension GameEngine {
    static let staffTermsMinimumStaff = 5

    func staffTermsUnlocked(companyID: Int) -> Bool {
        guard let co = state.company(companyID) else { return false }
        return co.managerID != nil || state.staff(of: co).count >= Self.staffTermsMinimumStaff
    }
}
