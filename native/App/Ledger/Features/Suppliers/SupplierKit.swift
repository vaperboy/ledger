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
        "marketing": "event_marketing", "tempstaff": "temp_staffing", "guards": "guarding_contract",
        "potatoes": "fresh_produce", "fruit": "fresh_fruit_and_vegetables", "rice": "pantry_drinks_and_dry_goods", "citrus": "fresh_fruit_and_vegetables", "coffee": "pantry_drinks_and_dry_goods", "vegetables": "fresh_produce", "greens": "fresh_produce", "dates": "pantry_drinks_and_dry_goods",
        "tea": "pantry_drinks_and_dry_goods", "avocados": "fresh_fruit_and_vegetables", "sugarcane": "wheat_and_barley_tonne", "wool": "summer_dresses_and_linen", "soybeans": "wheat_and_barley_tonne", "maize": "wheat_and_barley_tonne", "machineParts": "building_supplies", "boat": "bulk_cargo",
    ]

    static func keys(_ good: GoodID) -> [String] { [cells[good.rawValue] ?? good.rawValue, good.rawValue] }
}

enum SupplierWords {
    static func perPack(_ unitPrice: Double, packUnits: Int, packName: String, _ cur: Currency) -> String {
        "\(MBMoneyFormat.price(unitPrice * Double(max(1, packUnits)), cur).text) per \(packName)"
    }

    static func coverage(_ o: SupplierOffer) -> String {
        if o.isFull { return "Full: promised \(o.promised) a week" }
        if o.coverage >= 1 { return "Covers the whole weekly need" }
        return "Covers \(Figures.percent(o.coverage, decimals: 0)) of the weekly need"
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
