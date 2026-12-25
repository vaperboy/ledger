import Foundation
import Businesses

enum TradeArt {
    private static let cellOverrides: [String: String] = [
        "foodtruck": "foodtruck", "taxi": "taxi_cmf", "airline": "plane_s",
        "shipping": "ship_s", "salmon": "fishing_gear", "farm": "farm_tractor",
    ]

    private static let ownPictureTrades: Set<String> = [
        "wholesale", "fuelstation", "laundry", "pharmacy", "optician", "vet", "nursery", "carehome", "florist", "butcher", "bookshop",
        "jeweller", "bikeshop", "phonerepair", "pub", "icecream", "cinema", "theatre", "recycling", "moving", "solar", "printer",
    ]

    static func ownPicture(tradeID: String) -> String? {
        ownPictureTrades.contains(tradeID) ? "trade." + tradeID : nil
    }

    private static let ruleOverrides: [String: (kind: String, squareMetres: Double?)] = [
        "indoorski": ("slope", nil), "resrent": ("home", 600), "comrent": ("office", 600),
        "parking": ("yard", 300), "club": ("gym", 600),
    ]

    static func hero(tradeID: String, premisesKind: String?, squareMetres: Double, companyID: Int) -> MBArtKey {
        if let cell = cellOverrides[tradeID] { return .cell(sheet: "items", cell: cell) }
        if let own = ownPicture(tradeID: tradeID) { return .file(own) }
        if let rule = ruleOverrides[tradeID] {
            return premises(kind: rule.kind, squareMetres: rule.squareMetres ?? squareMetres, variant: companyID % 3)
        }
        return premises(kind: premisesKind, squareMetres: squareMetres, variant: companyID % 3)
    }

    static func crest(logoID: String, tradeID: String) -> MBArtKey {
        logo(logoID) ?? .file("trade.\(tradeID)")
    }

    static func logo(_ logoID: String) -> MBArtKey? {
        guard !logoID.isEmpty else { return nil }
        if let asset = LogoCatalogue.logo(logoID)?.asset, !asset.isEmpty { return .file(asset) }
        return ArtLibrary.logoKey(for: logoID).map { MBArtKey.cell(sheet: "logos", cell: $0) }
    }

    static func property(kind tradeID: String, propertyID: Int) -> MBArtKey {
        let rule = ruleOverrides[tradeID]
        return premises(kind: rule?.kind ?? "home", squareMetres: rule?.squareMetres ?? 600, variant: propertyID % 3)
    }

    static func equipment(_ equipmentID: String, tradeID: String) -> MBArtKey {
        .file(ArtAsset.equipment(equipmentID, trade: tradeID))
    }

    private static func premises(kind: String?, squareMetres: Double, variant: Int) -> MBArtKey {
        let base = ArtLibrary.premisesKey(kind: kind, squareMetres: squareMetres, variant: 0)
        if base.hasPrefix("none-") { return .file("premises.\(base).1") }
        return variant == 0 ? .cell(sheet: "premises", cell: base) : .file("premises.\(base).\(variant)")
    }
}
