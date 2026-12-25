import Foundation
import GameCore
import Finance
import Businesses

enum CitySettlements {
    static func book(_ s: inout GameState, _ item: OnlineSettlement, amount: Double, data: GameData? = nil) -> Bool {
        let held = item.kind == "city_job" && amount == 0 && item.accountAmount > 0 ? data : nil
        let pay = held.map { item.accountAmount * OnlineSettlements.gameRate(item.currency, s, $0) } ?? amount
        let worked = item.kind == "city_job" && pay > 0
            && OnlineSettlements.companyID(fromKey: item.companyKey).map { CityWork.accept(&s, companyID: $0, jobID: item.id, price: pay) } == true
        if worked, let held { OnlineSettlements.noteWalletMovement(&s, item, data: held) }
        if !worked, amount.isFinite, amount != 0 {
            Ledger.move(&s, amount, why: item.label.isEmpty ? "City" : item.label)
        }
        let floors = item.meta["floors"].int
        if item.kind == "city_rebuilt", floors > 0, let data { BuildingFloorWeek.finish(&s, placeID: item.meta["place"].string, floors: floors, data: data) }
        let release = item.meta["release"].string
        if !release.isEmpty { _ = s.releaseCityHolding(placeID: release) }
        let title = item.meta["title"].string
        if !title.isEmpty {
            _ = s.addMessage(from: "City", title: title, body: item.label,
                             tone: item.meta["tone"].string.isEmpty ? "n" : item.meta["tone"].string, sev: 1)
        }
        return true
    }
}
