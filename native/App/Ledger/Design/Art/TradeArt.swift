import Foundation

enum TradeArt {
    private static let cellOverrides: [String: String] = [
        "foodtruck": "foodtruck", "taxi": "taxi_cmf", "airline": "plane_s",
        "shipping": "ship_s", "salmon": "fishing_gear", "farm": "farm_tractor",
    ]

    private static let ruleOverrides: [String: (kind: String, squareMetres: Double?)] = [
        "indoorski": ("slope", nil), "resrent": ("home", 600), "comrent": ("office", 600),
        "parking": ("yard", 300), "club": ("gym", 600),
    ]

    static func hero(tradeID: String, premisesKind: String?, squareMetres: Double, companyID: Int) -> MBArtKey {
        if let cell = cellOverrides[tradeID] { return .cell(sheet: "items", cell: cell) }
        if let rule = ruleOverrides[tradeID] {
            return premises(kind: rule.kind, squareMetres: rule.squareMetres ?? squareMetres, variant: companyID % 3)
        }
        return premises(kind: premisesKind, squareMetres: squareMetres, variant: companyID % 3)
    }

    static func crest(logoID: String, tradeID: String) -> MBArtKey {
        logoID.isEmpty ? .file("trade.\(tradeID)") : .cell(sheet: "logos", cell: logoID)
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
