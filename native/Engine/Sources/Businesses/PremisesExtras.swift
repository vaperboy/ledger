import Foundation
import GameCore
import Countries
import Finance

public enum PremisesExtras {

    public static func isHomeTrade(_ bd: Trade) -> Bool { bd.premisesKind == "home" }
    public static func placeKind(_ bd: Trade) -> String { bd.raw["prem45"].isNull ? "office" : bd.raw["prem45"][0].string }
    public static func placeWord(_ bd: Trade) -> String { ["office": "office", "industrial": "workshop", "warehouse": "warehouse", "retail": "shop", "clinic": "clinic"][placeKind(bd)] ?? "place" }
    public static func heads(_ state: GameState, _ co: Company) -> Int { state.staff(of: co).count + (co.managerID != nil ? 1 : 0) + (co.managerID == nil && co.ownerHours > 0 ? 1 : 0) }
    public static func onSiteHeads(_ state: GameState, _ co: Company) -> Int {
        state.staff(of: co).filter { Workplaces.needsPlace(role: $0.role) }.count + (co.managerID != nil ? 1 : 0) + (co.managerID == nil && co.ownerHours > 0 ? 1 : 0)
    }
    public static func wantedSquareMetres(_ state: GameState, _ co: Company, _ bd: Trade) -> Double {
        let o = max(20, (Double(max(3, onSiteHeads(state, co) + 1)) * 9 / 5).rounded() * 5)
        if !bd.raw["prem45"].isNull && bd.raw["prem45"][0].string != "office" {
            return max(o, (bd.raw["prem45"][1].double * max(0.3, min(1, co.size)) * 0.6 / 5).rounded() * 5)
        }
        return o
    }
    public static func wantedPremisesSquareMetres(_ state: GameState, _ co: Company, _ bd: Trade) -> Double {
        isHomeTrade(bd) ? wantedSquareMetres(state, co, bd) : max(10, jsRound(bd.premisesM2 * co.size))
    }
    public static func wantedPlaceKind(_ bd: Trade) -> String? {
        guard let k = bd.premisesKind, k != "none" else { return nil }
        return k == "home" ? placeKind(bd) : k
    }
    public static func isAtHome(_ state: GameState, _ co: Company, _ bd: Trade) -> Bool { isHomeTrade(bd) && !state.premises(of: co).hasPlace }
    public static func hasOutgrownHome(_ state: GameState, _ co: Company, _ bd: Trade) -> Bool { isAtHome(state, co, bd) && onSiteHeads(state, co) >= 4 }

    public static func weekly(_ s: inout GameState, data: GameData) {
        for i in s.companies.indices where s.companies[i].status == .open {
            guard let bd = data.catalog[s.companies[i].type], hasOutgrownHome(s, s.companies[i], bd) else { continue }
            let k = onSiteHeads(s, s.companies[i]) >= 6 ? 2.0 : 1.0
            s.companies[i].set(CompanyKey.mood, max(25, (s.companies[i].value(CompanyKey.mood).isNull ? 60 : s.companies[i].num(CompanyKey.mood)) - k))
            s.companies[i].quality = max(35, s.companies[i].quality - 0.3 * k)
        }
    }

    public struct FreeSpace: Equatable, Sendable { public var companyID: Int; public var propertyID: Int; public var name: String; public var freeSquareMetres: Double }

    public static func freeSpace(_ s: GameState, cityID: String, squareMetres m2: Double) -> [FreeSpace] {
        s.holdings.idle(of: s.playerOwner, kind: .building).compactMap { r in
            let space = r.detail[BuildingDetail.squareMetres]?.double ?? 0
            guard r.detail[BuildingDetail.city]?.string == cityID, space >= m2 else { return nil }
            return FreeSpace(companyID: 0, propertyID: r.ref.id, name: r.detail[BuildingDetail.title]?.string ?? "Your building", freeSquareMetres: space)
        }
    }
}
