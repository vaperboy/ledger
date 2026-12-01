import Foundation

enum TradeArt {
    static func hero(tradeID: String, premisesKind: String?, squareMetres: Double, companyID: Int) -> MBArtKey {
        .cell(sheet: "items", cell: "warehouse")
    }

    static func crest(logoID: String, tradeID: String) -> MBArtKey {
        .file(logoID)
    }

    static func property(kind tradeID: String, propertyID: Int) -> MBArtKey {
        .cell(sheet: "items", cell: "warehouse")
    }

    static func equipment(_ equipmentID: String, tradeID: String) -> MBArtKey {
        .file(ArtAsset.equipment(equipmentID, trade: tradeID))
    }
}
