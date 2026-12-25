import SwiftUI
import GameCore
import Countries
import Businesses
import Simulation

enum GoodPictures {
    static let own: Set<String> = [
        "cheese", "chocolate", "flour", "potatoes", "fruit", "rice", "citrus", "coffee", "vegetables", "greens", "dates", "tea", "avocados", "sugarcane", "wool", "soybeans", "maize", "machineParts", "boat",
    ]

    static func cell(_ good: String) -> String? { own.contains(good) ? "good_" + good : nil }
}

enum SupplierArt {
    private static let cells: [String: String] = [
        "grain": "wheat_and_barley_tonne", "malt": "wheat_and_barley_tonne",
        "milk": "milk_and_dairy_1_000_litres", "bread": "bread_rolls",
        "cocoa": "tea_and_hot_chocolate", "oliveOil": "pantry_drinks_and_dry_goods",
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

    static var all: [String: [String]] {
        Set(cells.keys).union(GoodPictures.own).reduce(into: [:]) { $0[$1] = keys(GoodID(rawValue: $1)) }
    }

    static func keys(_ good: GoodID) -> [String] {
        if let own: String = GoodPictures.cell(good.rawValue) { return [own] }
        return [cells[good.rawValue] ?? good.rawValue, good.rawValue]
    }
}

enum SupplierWords {
    static func money(_ value: Double, _ cur: Currency) -> String {
        abs(value / cur.rate) < 10 ? MBMoneyFormat.price(value, cur).text : MBMoneyFormat.parts(value, currency: cur, signed: false, short: false).text
    }

    static func perPack(_ unitPrice: Double, weeklyOrder: Int, packUnits: Int, packName: String, _ cur: Currency) -> String {
        if weeklyOrder < packUnits {
            let unit: String = packName.split(separator: " ").last.map(String.init) ?? ""
            return "\(money(unitPrice, cur)) \(SupplierListModel.perUnit(unit))"
        }
        return "\(money(unitPrice * Double(max(1, packUnits)), cur)) per \(packName)"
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
