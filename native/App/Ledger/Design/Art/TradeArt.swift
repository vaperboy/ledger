import Foundation

enum TradeArt {
    static func hero(tradeID: String, premisesKind: String?, squareMetres: Double, companyID: Int) -> MBArtKey {
        switch tradeID {
        case "foodtruck": return .cell(sheet: "items", cell: "foodtruck")
        case "taxi": return .cell(sheet: "items", cell: "taxi_cmf")
        case "airline": return .cell(sheet: "items", cell: "plane_s")
        case "shipping": return .cell(sheet: "items", cell: "ship_s")
        case "salmon": return .cell(sheet: "items", cell: "fishing_gear")
        case "farm": return .cell(sheet: "items", cell: "farm_tractor")
        case "indoorski": return premises(kind: "slope", squareMetres: squareMetres, companyID: companyID)
        case "resrent": return premises(kind: "home", squareMetres: 600, companyID: companyID)
        case "comrent": return premises(kind: "office", squareMetres: 600, companyID: companyID)
        case "parking": return premises(kind: "yard", squareMetres: 300, companyID: companyID)
        case "club": return premises(kind: "gym", squareMetres: 600, companyID: companyID)
        default: return premises(kind: premisesKind ?? "none", squareMetres: squareMetres, companyID: companyID)
        }
    }

    private static func premises(kind: String, squareMetres: Double, companyID: Int) -> MBArtKey {
        let base: String = ArtLibrary.premisesKey(kind: kind, squareMetres: squareMetres, variant: 0)
        let variant: Int = companyID % 3
        if base.hasPrefix("none-") { return .file("premises.\(base).1") }
        if variant == 0 { return .cell(sheet: "premises", cell: base) }
        return .file("premises.\(base).\(variant)")
    }
}
