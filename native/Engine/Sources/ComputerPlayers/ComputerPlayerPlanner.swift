public enum ComputerPlayerPlanner {
    public static func plan(profile: ComputerPlayerProfile, holdings: ComputerPlayerHoldings, market: CountryMarketView, recipes: [ProducerRecipe] = [], seed: Int) -> [PlannedAction] {
        var context = PlanContext(profile: profile, holdings: holdings, market: market, recipes: recipes, seed: seed)
        ListingMaintenance.run(&context)
        SellerPolicy.run(&context)
        RestockPolicy.run(&context)
        EquipmentPolicy.run(&context)
        LandlordPolicy.run(&context)
        BusinessPolicy.run(&context)
        return context.actions
    }
}
