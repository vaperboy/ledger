import Foundation

enum TradeArt {
    static func equipment(_ equipmentID: String, tradeID: String) -> MBArtKey {
        .file(ArtAsset.equipment(equipmentID, trade: tradeID))
    }
}
