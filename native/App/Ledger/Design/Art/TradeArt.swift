import Foundation

enum TradeArt {
    static func property(kind tradeID: String, propertyID: Int) -> MBArtKey {
        let kind: String
        let squareMetres: Double
        switch tradeID {
        case "comrent": kind = "office"; squareMetres = 600
        case "parking": kind = "yard"; squareMetres = 300
        default: kind = "home"; squareMetres = 600
        }
        let base = ArtLibrary.premisesKey(kind: kind, squareMetres: squareMetres, variant: 0)
        let variant = ((propertyID % 3) + 3) % 3
        return variant == 0 ? .cell(sheet: "premises", cell: base) : .file("premises.\(base).\(variant)")
    }
}
