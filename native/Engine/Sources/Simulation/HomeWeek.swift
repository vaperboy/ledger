import Foundation
import GameCore
import Countries
import Businesses
import Finance

public extension GameEngine {
    func homeWeeklyCost(_ key: String) -> Double {
        guard let home = home(key) else { return 0 }
        if home.isLuxury {
            return jsRound((luxuryPieces.first { HomeKey.luxury($0.id) == key }.map { $0.item.upkeep * $0.paid / 52 }) ?? 0)
        }
        return state.weeklyHomeCost(area: home.area, value: home.value, costIndex: homeCountry.costIndex)
    }

    mutating func runHomesWeek() {
        let owned = homes().filter { !$0.isLuxury }
        for home in owned {
            let cost = state.weeklyHomeCost(area: home.area, value: home.value, costIndex: homeCountry.costIndex)
            guard cost > 0 else { continue }
            update { s, _, _ in
                Payments.playerPays(&s, cost, label: "Home tax and power: \(home.title)")
                s.books.add("oth", cost)
            }
        }
        runMuseumTickets()
        ageWine()
        settleGarages()
        refreshHomeCollections()
    }

    private mutating func ageWine() {
        guard state.luxuryRecords.contains(where: { HomeCatalog.wine($0["k"].string) != nil }) else { return }
        update { s, _, _ in
            s.luxuryRecords = s.luxuryRecords.map { x in
                guard let wine = HomeCatalog.wine(x["k"].string) else { return x }
                var out = x
                out["val"] = .number(jsRound(x["price"].double * wine.ageFactor(years: Double(s.week - x["w"].int) / 52)))
                return out
            }
        }
    }
}
