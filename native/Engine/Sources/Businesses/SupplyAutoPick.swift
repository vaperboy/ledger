import Foundation
import GameCore

public enum SupplyAutoPick {
    public static let automaticGroups: Set<String> = ["Stock", "Upkeep"]

    public static func isAutomatic(group: String) -> Bool { automaticGroups.contains(group) }

    public static func assign(_ s: inout GameState, companyID: Int, data: GameData) {
        guard let i = s.companyIndex(companyID), let bd = data.catalog[s.companies[i].type] else { return }
        linkOwnSuppliers(&s, companyID: companyID, bd, data: data)
    }

    static func linkOwnSuppliers(_ s: inout GameState, companyID: Int, _ bd: Trade, data: GameData) {
        guard let co = s.company(companyID) else { return }
        let kinds: [IntercompanySupply.Kind] = IntercompanySupply.kindsFor(co)
        for line in SupplyCatalogue.lines(co, bd) where isAutomatic(group: line.group) && !line.automatic {
            guard let k = kinds.first(where: { (x: IntercompanySupply.Kind) -> Bool in x.id == line.id }),
                  IntercompanySupply.link(s, buyer: companyID, kind: k.id) == nil,
                  SupplyDeals.governedBy(s, co, input: k.id) == nil else { continue }
            let own: [Company] = IntercompanySupply.suppliers(s, for: co, kind: k)
            guard let best = own.max(by: { (a: Company, b: Company) -> Bool in s.staff(of: a).count != s.staff(of: b).count ? s.staff(of: a).count < s.staff(of: b).count : a.id > b.id }) else { continue }
            IntercompanySupply.setSupplier(&s, buyer: companyID, kind: k.id, supplier: best.id, mode: "mkt")
        }
    }
}
