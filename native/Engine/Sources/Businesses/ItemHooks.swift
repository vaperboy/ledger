import Foundation
import GameCore

public enum ItemHooks {
    public static func weekly(_ s: inout GameState, _ i: Int, data: GameData) {
        RetailItems.weekly(&s, i, data: data)
        IndustrialItems.weekly(&s, i, data: data)
        ProfessionalServices.weekly(&s, i, data: data)
        AppointmentServices.weekly(&s, i, data: data)
        JobContracts.weekly(&s, i, data: data)
        RentalUnits.weekly(&s, i, data: data)
        TransportItems.weekly(&s, i, data: data)
        VenueItems.weekly(&s, i, data: data)
        FinanceItems.weekly(&s, i, data: data)
        let co = s.companies[i]
        if co.status == .open, ItemTradeGroups.food.contains(co.type) { _ = FoodRecipes.apply(&s, companyID: co.id, data: data, trades: ItemTradeGroups.food) }
    }

    public static func opening(_ s: inout GameState, companyID: Int, data: GameData) {
        RetailItems.install(&s, companyID: companyID, data: data)
        IndustrialItems.install(&s, companyID: companyID, data: data)
        AppointmentServices.install(&s, companyID: companyID, data: data)
        if let i = s.companyIndex(companyID), SalesItems.isBare(s.companies[i]) { ProfessionalServices.prepare(&s, companyID: companyID, data: data) }
        JobContracts.install(&s, companyID: companyID, data: data)
        _ = FoodRecipes.apply(&s, companyID: companyID, data: data, trades: ItemTradeGroups.food)
    }

    public static func cogsFactor(_ s: GameState, companyID: Int, data: GameData) -> Double {
        RetailItems.cogsFactor(s, companyID: companyID, data: data) * VenueItems.cogsFactor(s, companyID: companyID, data: data)
    }
}
