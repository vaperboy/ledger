import Foundation
import GameCore
import Businesses

public extension GameEngine {
    func brandActionOffers(companyID: Int) -> [BrandActions.Offer] {
        BrandActions.Kind.allCases.compactMap { BrandActions.offer(state, companyID: companyID, kind: $0, data: data) }
    }

    mutating func runBrandAction(companyID: Int, kind: BrandActions.Kind) -> String? {
        var refusal: String?
        update { s, d, _ in refusal = BrandActions.run(&s, companyID: companyID, kind: kind, data: d) }
        return refusal
    }
}
