import Foundation
import GameCore
import Countries
import Finance

public enum Sourcing {
    public static let outsideSupplierEvents: Set<String> = ["g_supply", "g_supbust", "pr_raw", "p_matprice", "pr_flour", "l_fuel", "r_carrier"]

    public static func suppliedFromInside(_ s: GameState, companyID: Int) -> Bool {
        IntercompanySupply.links(s).contains { l in
            l.buyerID == companyID && IntercompanySupply.kind(l.kindID)?.category == "cogs" && s.company(l.supplierID)?.status == .open
        }
    }

    public static func shields(_ s: GameState, companyID: Int, eventID: String) -> Bool {
        outsideSupplierEvents.contains(eventID) && suppliedFromInside(s, companyID: companyID)
    }
}
