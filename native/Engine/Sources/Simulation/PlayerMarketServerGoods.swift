import Foundation
import GameCore
import Finance
import Businesses
import PlayerMarket

public struct ServerGoodsListing: Equatable, Sendable {
    public var serverID: String
    public var sellerName: String
    public var mine: Bool
    public var countryCode: String
    public var good: String
    public var quantity: Int
    public var unitPrice: Double
    public var daysLeft: Int
    public var computer: Bool

    public init(serverID: String, sellerName: String, mine: Bool, countryCode: String, good: String, quantity: Int, unitPrice: Double, daysLeft: Int, computer: Bool = false) {
        self.serverID = serverID
        self.sellerName = sellerName
        self.mine = mine
        self.countryCode = countryCode
        self.good = good
        self.quantity = quantity
        self.unitPrice = unitPrice
        self.daysLeft = daysLeft
        self.computer = computer
    }
}

public enum MarketBuyRoute: Equatable, Sendable {
    case server(String)
    case serverBusiness(String)
    case local
    case gone
}

struct ServerGoodsMirror: Codable, Equatable {
    var localIDs: [String: Int] = [:]
    var shadowSellers: [String] = []
    var approved: [Int] = []
    var appliedTrades: [String] = []
    var places: [String: Int]?
    var realDaysLeft: [String: Int]?

    static let neverOnTheOwnClock = 52 * 7 * 30
}

extension GameState {
    static let shadowStockMark = "srv"

    var serverGoodsMirror: ServerGoodsMirror {
        get { rest[StateKey.playerMarketServer]?.decoded(as: ServerGoodsMirror.self) ?? ServerGoodsMirror() }
        set {
            if newValue == ServerGoodsMirror() {
                rest.removeValue(forKey: StateKey.playerMarketServer)
            } else {
                rest[StateKey.playerMarketServer] = JSONValue(encoding: newValue)
            }
        }
    }
}

public extension GameEngine {
    func serverListingID(forLocal listingID: Int) -> String? {
        let mirror = state.serverGoodsMirror
        return mirror.localIDs.first { $0.value == listingID }?.key ?? mirror.places?.first { $0.value == listingID }?.key
    }

    func marketBuyRoute(listingID: Int) -> MarketBuyRoute {
        if let remote = serverBusinessListing(localID: listingID) { return .serverBusiness(remote.id) }
        if let serverID = serverListingID(forLocal: listingID) { return .server(serverID) }
        guard let listing = state.marketWorld.market.listing(listingID), listing.kind != .goods else { return .gone }
        return .local
    }

    func localListingID(forServer serverID: String) -> Int? { state.serverGoodsMirror.localIDs[serverID] }

    func goodsListingParts(_ listingID: Int) -> (good: String, countryCode: String, quantity: Int, unitPrice: Double)? {
        guard let listing = state.marketWorld.market.listing(listingID), listing.kind == .goods, let good = listing.good else { return nil }
        return (good.rawValue, listing.countryCode, listing.quantity, listing.unitPrice)
    }

    mutating func attachServerListing(localID: Int, serverID: String) {
        update { s, _, _ in
            var mirror = s.serverGoodsMirror
            mirror.localIDs[serverID] = localID
            s.serverGoodsMirror = mirror
            s.attachListedGoods(listingID: localID, serverID: serverID)
        }
    }

    mutating func mirrorServerGoods(_ listings: [ServerGoodsListing]) {
        let listings = listings.filter { !$0.computer || $0.mine }
        update { s, _, _ in
            var world = s.marketWorld
            var mirror = s.serverGoodsMirror
            let today = s.marketToday
            let live = Set(listings.map(\.serverID))
            let goneIDs = mirror.localIDs.filter { !live.contains($0.key) }
            let goneLocal = Set(goneIDs.values)
            world.market.listings.removeAll { goneLocal.contains($0.id) }
            for key in goneIDs.keys { mirror.localIDs[key] = nil }
            var realDays: [String: Int] = [:]
            for item in listings { if let local = mirror.localIDs[item.serverID] { realDays[String(local)] = item.daysLeft } }
            s.removeShadowStock(sellers: mirror.shadowSellers)
            for name in mirror.shadowSellers { world.computerCash[name] = nil }
            var shadowSellers: [String] = []
            for item in listings where item.quantity > 0 && item.unitPrice > 0 && !item.mine {
                let seller: OwnerRef = item.mine ? s.playerOwner : .player(item.sellerName)
                let expires = today + ServerGoodsMirror.neverOnTheOwnClock
                let good = GoodID(rawValue: item.good)
                if let local = mirror.localIDs[item.serverID], let index = world.market.listingIndex(local) {
                    world.market.listings[index].quantity = item.quantity
                    world.market.listings[index].unitPrice = item.unitPrice
                    world.market.listings[index].expiresOnDay = expires
                } else {
                    let local = ListingActions.addMirroredGoods(to: &world.market, seller: seller, countryCode: item.countryCode, good: good, quantity: item.quantity,
                                                                unitPrice: item.unitPrice, today: today, expiresOnDay: expires)
                    mirror.localIDs[item.serverID] = local
                }
                if let local = mirror.localIDs[item.serverID] { realDays[String(local)] = item.daysLeft }
                if !item.mine {
                    s.addShadowStock(owner: seller, good: good, quantity: item.quantity, unitPrice: item.unitPrice, countryCode: item.countryCode)
                    if !shadowSellers.contains(item.sellerName) { shadowSellers.append(item.sellerName) }
                }
            }
            mirror.shadowSellers = shadowSellers
            mirror.realDaysLeft = realDays.isEmpty ? nil : realDays
            s.serverGoodsMirror = mirror
            s.takeDownMirroredGoodsListings(world: &world)
            mirror = s.serverGoodsMirror
            s.marketWorld = world
            s.serverGoodsMirror = mirror
        }
    }

    mutating func approveServerAction(listingID: Int) {
        update { s, _, _ in
            var mirror = s.serverGoodsMirror
            guard mirror.localIDs.values.contains(listingID), !mirror.approved.contains(listingID) else { return }
            mirror.approved.append(listingID)
            s.serverGoodsMirror = mirror
        }
    }

    func serverConfirmationNeeded(listingID: Int) -> Bool {
        let mirror = state.serverGoodsMirror
        return mirror.localIDs.values.contains(listingID) && !mirror.approved.contains(listingID)
    }

    internal mutating func consumeServerApproval(listingID: Int) -> MarketActionResult? {
        guard state.serverGoodsMirror.localIDs.values.contains(listingID) else { return nil }
        if serverConfirmationNeeded(listingID: listingID) { return .refused("This listing lives on the game server. Connect and try again.") }
        update { s, _, _ in
            var mirror = s.serverGoodsMirror
            mirror.approved.removeAll { $0 == listingID }
            s.serverGoodsMirror = mirror
        }
        return nil
    }

    mutating func clearServerGoodsMirror() {
        mirrorServerGoods([])
    }
}

extension GameState {
    mutating func addShadowStock(owner: OwnerRef, good: GoodID, quantity: Int, unitPrice: Double, countryCode: String) {
        let before = Set(holdings.held(by: owner, kind: .stockLot).map(\.ref))
        addMarketStock(owner: owner, good: good, quantity: quantity, unitCost: unitPrice, countryCode: countryCode)
        for record in holdings.held(by: owner, kind: .stockLot) where !before.contains(record.ref) {
            var detail = record.detail
            detail[Self.shadowStockMark] = .bool(true)
            try? holdings.setDetail(record.ref, detail)
        }
    }

    mutating func removeShadowStock(sellers: [String]) {
        for name in sellers {
            for record in holdings.held(by: .player(name), kind: .stockLot) where record.detail[Self.shadowStockMark] != nil {
                _ = try? holdings.remove(record.ref)
            }
        }
    }
}

public struct ServerGoodsPurchase: Equatable, Sendable {
    public var tradeID: String
    public var good: String
    public var quantity: Int
    public var unitPrice: Double
    public var total: Double
    public var fromCountryCode: String
    public var toCountryCode: String
    public var transitDays: Int

    public init(tradeID: String, good: String, quantity: Int, unitPrice: Double, total: Double, fromCountryCode: String, toCountryCode: String, transitDays: Int) {
        self.tradeID = tradeID
        self.good = good
        self.quantity = quantity
        self.unitPrice = unitPrice
        self.total = total
        self.fromCountryCode = fromCountryCode
        self.toCountryCode = toCountryCode
        self.transitDays = transitDays
    }
}

public extension GameEngine {
    @discardableResult
    mutating func bookServerPurchase(_ purchase: ServerGoodsPurchase) -> Bool {
        var booked = false
        update { s, _, _ in booked = s.bookServerPurchase(purchase) }
        return booked
    }

    func serverPurchaseBooked(_ tradeID: String) -> Bool { state.serverGoodsMirror.appliedTrades.contains(tradeID) }
}

extension GameState {
    static let appliedTradesKept = 200

    mutating func bookServerPurchase(_ purchase: ServerGoodsPurchase) -> Bool {
        var mirror = serverGoodsMirror
        guard !mirror.appliedTrades.contains(purchase.tradeID), purchase.quantity > 0, purchase.total.isFinite, purchase.total >= 0 else { return false }
        mirror.appliedTrades.append(purchase.tradeID)
        if mirror.appliedTrades.count > Self.appliedTradesKept { mirror.appliedTrades.removeFirst(mirror.appliedTrades.count - Self.appliedTradesKept) }
        serverGoodsMirror = mirror
        let good = GoodID(rawValue: purchase.good)
        if purchase.transitDays <= 0 {
            addMarketStock(owner: playerOwner, good: good, quantity: purchase.quantity, unitCost: purchase.unitPrice, countryCode: purchase.toCountryCode)
        } else {
            var world = marketWorld
            var delivery = Delivery(buyer: playerOwner, good: good, quantity: purchase.quantity, fromCountryCode: purchase.fromCountryCode, toCountryCode: purchase.toCountryCode,
                                    unitCost: purchase.unitPrice, arrivesOnDay: marketToday + purchase.transitDays)
            delivery.exchangeRate = exchangeRate(from: purchase.fromCountryCode)
            world.deliveries.append(delivery)
            marketWorld = world
        }
        return true
    }
}

public enum PlayerMarketSettlements {
    public static let saleKind = "pm_sale"
    public static let handledKinds: Set<String> = ["pm_sale", "pm_purchase", "pm_listing_expired"]

    static func book(_ s: inout GameState, _ item: OnlineSettlement, amount: Double) -> Bool {
        guard handledKinds.contains(item.kind) else { return false }
        if item.kind == "pm_purchase" {
            if amount.isFinite, amount != 0 { Ledger.move(&s, amount, why: item.label.isEmpty ? "Marketplace purchase" : item.label) }
            if !item.meta["package"].object.isEmpty { s.receivePlace(item.meta["package"], saleID: item.meta["tradeID"].string, serverID: item.meta["assetIDs"].array.first?["newID"].int ?? 0) }
            let good = item.meta["good"].string
            if !good.isEmpty, item.meta["kind"].string == "goods" {
                _ = s.bookServerPurchase(ServerGoodsPurchase(tradeID: item.meta["tradeID"].string, good: good, quantity: item.meta["quantity"].int, unitPrice: item.meta["unitPrice"].double,
                                                              total: item.meta["price"].double, fromCountryCode: item.meta["fromCountryCode"].string,
                                                              toCountryCode: item.meta["toCountryCode"].string, transitDays: item.meta["transitDays"].int))
            }
            if item.meta["kind"].string == "equipmentOrVehicle" {
                for row in item.meta["assetIDs"].array {
                    s.receiveMarketMachine(tradeID: item.meta["tradeID"].string, model: good, kind: row["kind"].string, serverID: row["newID"].int,
                                           ageYears: item.meta["ageYears"].int, price: item.meta["price"].double)
                }
            }
            return true
        }
        if item.kind == "pm_listing_expired" {
            s.dropMirroredPlaceListing(item.meta["listingID"].string)
            s.releaseListedGoods { $0.serverID == item.meta["listingID"].string }
        }
        guard item.kind == saleKind else { return true }
        if s.bookClosingSale(listingID: item.meta["listingID"].string, quantity: item.meta["quantity"].int, amount: amount) { return true }
        if let kind = ListingKind(rawValue: item.meta["kind"].string), kind == .plot || kind == .buildingForSale || kind == .equipmentOrVehicle {
            for row in item.meta["assets"].array {
                guard let assetKind = AssetKind(rawValue: row["kind"].string) else { continue }
                s.releasePlace(AssetRef(kind: assetKind, id: row["id"].int))
            }
            var mirror = s.serverGoodsMirror
            if let localID = mirror.places?[item.meta["listingID"].string] {
                var world = s.marketWorld
                world.market.listings.removeAll { $0.id == localID }
                s.marketWorld = world
                mirror.places?[item.meta["listingID"].string] = nil
                s.serverGoodsMirror = mirror
            }
        }
        let good = item.meta["good"].string
        let quantity = item.meta["quantity"].int
        if !good.isEmpty, quantity > 0 {
            let country = item.meta["countryCode"].string
            let code = country.isEmpty ? s.homeCountryCode : country
            let listingID = item.meta["listingID"].string
            s.releaseListedGoods(upTo: Double(quantity)) { $0.serverID == listingID }
            _ = s.takeMarketGoods(owner: s.playerOwner, good: GoodID(rawValue: good), quantity: Double(quantity), countryCode: code)
        }
        if amount.isFinite, amount != 0 { Ledger.move(&s, amount, why: item.label.isEmpty ? "Marketplace sale" : item.label) }
        return true
    }
}
