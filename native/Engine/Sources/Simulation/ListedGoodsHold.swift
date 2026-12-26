import Foundation
import GameCore
import Businesses
import PlayerMarket

public struct ServerOwnGoods: Equatable, Sendable {
    public var serverID: String
    public var good: String
    public var countryCode: String
    public var quantity: Int

    public init(serverID: String, good: String, countryCode: String, quantity: Int) {
        self.serverID = serverID
        self.good = good
        self.countryCode = countryCode
        self.quantity = quantity
    }
}

public struct ListedGoodsRow: Equatable, Sendable, Identifiable {
    public var id: String
    public var good: GoodID
    public var countryCode: String
    public var quantity: Int
}

extension GameState {
    func heldUnits(listingID: Int) -> Double {
        listedGoodsHolds.filter { $0.serverID == nil && $0.listingID == listingID }.reduce(0) { $0 + $1.quantity }
    }

    private func lot(_ id: Int, _ detail: [String: JSONValue], quantity: Double) -> HeldLot {
        var detail = detail
        detail[MarketStockDetail.quantity] = .number(quantity)
        detail[MarketStockDetail.value] = .number(quantity * (detail[MarketStockDetail.unitCost]?.double ?? 0))
        return HeldLot(id: id, detail: detail)
    }

    private mutating func setAside(good: GoodID, countryCode: String, quantity: Double) -> [HeldLot] {
        var remaining = quantity
        var taken: [HeldLot] = []
        let newest = marketLots(of: playerOwner, good: good, countryCode: countryCode).sorted {
            ($0.detail[MarketStockDetail.week]?.int ?? 0, $0.ref.id) > ($1.detail[MarketStockDetail.week]?.int ?? 0, $1.ref.id)
        }
        for record in newest where remaining > 0.000001 {
            let have = record.detail[MarketStockDetail.quantity]?.double ?? 0
            let amount = min(have, remaining)
            remaining -= amount
            if have - amount > 0.000001 {
                let rest = lot(record.ref.id, record.detail, quantity: have - amount)
                try? holdings.setDetail(record.ref, rest.detail)
                taken.append(lot(makeID(), record.detail, quantity: amount))
            } else {
                _ = try? holdings.remove(record.ref)
                taken.append(HeldLot(id: record.ref.id, detail: record.detail))
            }
        }
        return taken
    }

    mutating func holdListedGoods(listingID: Int, serverID: String? = nil, good: GoodID, countryCode: String, quantity: Double) {
        let lots = setAside(good: good, countryCode: countryCode, quantity: quantity)
        guard !lots.isEmpty else { return }
        var holds = listedGoodsHolds
        if let k = holds.firstIndex(where: { $0.serverID == serverID && (serverID != nil || $0.listingID == listingID) }) {
            holds[k].lots += lots
        } else {
            holds.append(ListedGoodsHold(listingID: listingID, serverID: serverID, good: good.rawValue, countryCode: countryCode, lots: lots))
        }
        listedGoodsHolds = holds
    }

    mutating func releaseListedGoods(upTo units: Double = .infinity, where matches: (ListedGoodsHold) -> Bool) {
        var holds = listedGoodsHolds
        var remaining = units
        for k in holds.indices where matches(holds[k]) {
            while remaining > 0.000001, let held = holds[k].lots.last {
                let amount = min(held.quantity, remaining)
                remaining -= amount
                var back = held
                if held.quantity - amount > 0.000001 {
                    holds[k].lots[holds[k].lots.count - 1] = lot(held.id, held.detail, quantity: held.quantity - amount)
                    back = lot(makeID(), held.detail, quantity: amount)
                } else {
                    holds[k].lots.removeLast()
                }
                let ref = AssetRef(kind: .stockLot, id: back.id)
                let free = holdings.record(ref) == nil ? ref : AssetRef(kind: .stockLot, id: makeID())
                try? holdings.add(HoldingRecord(ref: free, owner: playerOwner, detail: back.detail))
            }
        }
        holds.removeAll { $0.lots.isEmpty }
        listedGoodsHolds = holds
    }

    mutating func releaseLocalListing(_ listingID: Int) {
        releaseListedGoods { $0.serverID == nil && $0.listingID == listingID }
    }

    mutating func releaseEndedLocalListings(_ market: MarketState) {
        let open = Set(market.listings.map(\.id))
        guard listedGoodsHolds.contains(where: { $0.serverID == nil && !open.contains($0.listingID) }) else { return }
        releaseListedGoods { $0.serverID == nil && !open.contains($0.listingID) }
    }

    mutating func attachListedGoods(listingID: Int, serverID: String) {
        var holds = listedGoodsHolds
        guard let k = holds.firstIndex(where: { $0.serverID == nil && $0.listingID == listingID }) else { return }
        holds[k].serverID = serverID
        listedGoodsHolds = holds
    }

    mutating func keepListedGoods(known: Set<String>, live: [ServerOwnGoods]) {
        let liveIDs = Set(live.map(\.serverID))
        releaseListedGoods { hold in hold.serverID.map { known.contains($0) && !liveIDs.contains($0) } ?? false }
        for row in live where row.quantity > 0 {
            let held = listedGoodsHolds.filter { $0.serverID == row.serverID }.reduce(0) { $0 + $1.quantity }
            let wanted = Double(row.quantity)
            if held > wanted + 0.000001 {
                if known.contains(row.serverID) { releaseListedGoods(upTo: held - wanted) { $0.serverID == row.serverID } }
            } else if wanted > held + 0.000001 {
                holdListedGoods(listingID: serverGoodsMirror.localIDs[row.serverID] ?? 0, serverID: row.serverID, good: GoodID(rawValue: row.good), countryCode: row.countryCode, quantity: wanted - held)
            }
        }
    }
}

public extension GameEngine {
    var serverListedGoodsIDs: Set<String> { Set(state.listedGoodsHolds.compactMap(\.serverID)) }

    var listedGoodsRows: [ListedGoodsRow] {
        state.listedGoodsHolds.compactMap { hold in
            hold.serverID.map { ListedGoodsRow(id: $0, good: GoodID(rawValue: hold.good), countryCode: hold.countryCode, quantity: Int(saturating: hold.quantity.rounded())) }
        }
    }

    mutating func keepListedGoods(known: Set<String>, live: [ServerOwnGoods]) {
        update { s, _, _ in s.keepListedGoods(known: known, live: live) }
    }

    mutating func releaseServerListedGoods(serverID: String) {
        update { s, _, _ in s.releaseListedGoods { $0.serverID == serverID } }
    }
}
