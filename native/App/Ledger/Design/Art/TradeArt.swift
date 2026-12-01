import Foundation

enum TradeArt {
    private static let cellOverrides: [String: String] = [
        "foodtruck": "foodtruck", "taxi": "taxi_cmf", "airline": "plane_s",
        "shipping": "ship_s", "salmon": "fishing_gear", "farm": "farm_tractor",
    ]

    private static let premisesOverrides: [String: (kind: String, squareMetres: Double)] = [
        "indoorski": ("slope", 0), "resrent": ("home", 600), "comrent": ("office", 600),
        "parking": ("yard", 300), "club": ("gym", 600),
    ]

    static func hero(tradeID: String, premisesKind: String?, squareMetres: Double, companyID: Int) -> MBArtKey {
        if let cell = cellOverrides[tradeID] { return .cell(sheet: "items", cell: cell) }
        var kind = premisesKind
        var m2 = squareMetres
        if let o = premisesOverrides[tradeID] {
            kind = o.kind
            if o.squareMetres > 0 { m2 = o.squareMetres }
        }
        return premises(kind: kind, squareMetres: m2, variant: companyID % 3)
    }

    static func crest(logoID: String, tradeID: String) -> MBArtKey {
        logoID.isEmpty ? .file("trade.\(tradeID)") : .cell(sheet: "logos", cell: logoID)
    }

    private static func premises(kind: String?, squareMetres: Double, variant: Int) -> MBArtKey {
        let base = ArtLibrary.premisesKey(kind: kind ?? "none", squareMetres: squareMetres)
        if base.hasPrefix("none-") { return .file("premises.\(base).1") }
        return variant == 0 ? .cell(sheet: "premises", cell: base) : .file("premises.\(base).\(variant)")
    }
}
