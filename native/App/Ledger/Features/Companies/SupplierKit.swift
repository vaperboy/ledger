import SwiftUI
import GameCore
import Countries
import Businesses
import Simulation

enum SupplierArt {
    private static let cells: [String: String] = [
        "grain": "wheat_and_barley_tonne", "malt": "wheat_and_barley_tonne", "flour": "wheat_and_barley_tonne",
        "milk": "milk_and_dairy_1_000_litres", "cheese": "dairy_and_eggs", "bread": "bread_rolls",
        "chocolate": "snacks_and_sweets", "cocoa": "snacks_and_sweets", "oliveOil": "pantry_drinks_and_dry_goods",
        "wine": "wine_and_drinks", "beer": "beer_wine_and_spirits", "grapes": "fresh_fruit_and_vegetables", "olives": "fresh_produce",
        "clothes": "everyday_clothing", "cotton": "summer_dresses_and_linen", "fabric": "summer_dresses_and_linen",
        "timber": "timber_and_sheet_materials", "logs": "timber_and_sheet_materials", "furniture": "dining_chair",
        "steel": "building_supplies", "glass": "building_supplies", "bricks": "building_supplies", "cement": "building_supplies",
        "windows": "building_supplies", "sand": "building_supplies", "clay": "building_supplies", "limestone": "building_supplies",
        "wiring": "electrical_and_plumbing_fittings", "pipes": "electrical_and_plumbing_fittings",
        "ironOre": "bulk_cargo", "copper": "bulk_cargo",
        "livestock": "meat_and_fish_counter", "meat": "seasonal_meat", "salmon": "whole_fresh_salmon", "soap": "eco_cleaning_products",
        "medsupplies": "dental_products", "paper": "newspapers_and_magazines", "fuel": "premium_fuel_grade", "car": "cardealer.everyday_range",
        "van": "vans_and_light_commercials", "truck": "trucking.standard_run", "legal": "legal_templates_pack", "accounting": "annual_accounts_and_tax",
        "marketing": "event_marketing", "tempstaff": "temp_staffing", "guards": "guarding_contract", "power": "power.standard_supply",
    ]

    static func keys(_ good: GoodID) -> [String] { [cells[good.rawValue] ?? good.rawValue, good.rawValue] }
}

enum SupplierWords {
    static func priceWord(price: Double, reference: Double) -> (text: String, state: MBStatusPill.State) {
        guard reference > 0 else { return (text: "Seller's price", state: .closed) }
        let ratio: Double = price / reference
        if ratio < 0.9 { return (text: "Below market price", state: .ok) }
        if ratio > 1.1 { return (text: "Above market price", state: .tight) }
        return (text: "Fair price", state: .closed)
    }

    static func perPack(_ unitPrice: Double, packUnits: Int, packName: String, _ cur: Currency) -> String {
        "\(MBMoneyFormat.price(unitPrice * Double(max(1, packUnits)), cur).text) per \(packName)"
    }

    static func coverage(_ o: SupplierOffer) -> String {
        if o.isFull { return "Full: promised \(o.promised) a week" }
        if o.coverage >= 1 { return "Covers the whole weekly need" }
        return "Covers \(Int((o.coverage * 100).rounded())) percent of the weekly need"
    }
}

struct SupplierGoodPicture: View {
    var good: GoodID
    var name: String
    var size: CGFloat = MBRowMetrics.slot

    var body: some View {
        ProductPicture(keys: SupplierArt.keys(good), name: name, size: size)
    }
}
