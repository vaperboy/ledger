import Foundation
import PlayerMarket

public enum MarketListingGrouping {
    private struct Key: Hashable {
        var kind: ListingKind
        var good: String
        var sellerKind: SellerKind
        var isMine: Bool
        var countryCode: String
        var unitPrice: Double
        var ageYears: Int
        var isShopStock: Bool
    }

    private static func key(_ row: MarketListingRow) -> Key {
        Key(kind: row.kind, good: row.good?.rawValue ?? row.title, sellerKind: row.sellerKind, isMine: row.isMine, countryCode: row.countryCode, unitPrice: row.unitPrice, ageYears: row.ageYears, isShopStock: row.isShopStock)
    }

    public static func group(_ rows: [MarketListingRow]) -> [MarketListingRow] {
        var order: [Key] = []
        var members: [Key: [MarketListingRow]] = [:]
        var out: [MarketListingRow?] = []
        var slot: [Key: Int] = [:]
        for row in rows {
            guard row.kind == .equipmentOrVehicle else { out.append(row); continue }
            let k = key(row)
            if members[k] == nil { order.append(k); slot[k] = out.count; out.append(nil) }
            members[k, default: []].append(row)
        }
        for k in order {
            guard let list = members[k], var rep = list.max(by: { $0.id < $1.id }), let index = slot[k] else { continue }
            rep.quantity = list.reduce(0) { $0 + $1.quantity }
            rep.groupIDs = list.flatMap { $0.groupIDs.isEmpty ? [$0.id] : $0.groupIDs }.sorted()
            out[index] = rep
        }
        return out.compactMap { $0 }
    }
}
