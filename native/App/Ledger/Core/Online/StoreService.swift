import Foundation
import StoreKit
import Simulation

struct StoreState: Codable, Equatable, Sendable {
    var wallet = GoldWallet()
    var boxes: [String: Int] = [:]
    var pity = BoxPity()
    var firstPurchaseDone = false
    var cabinet = Cabinet()
    var boxesOpened = 0
    var starterBought: Bool? = nil
    var doubledPacks: [String]? = nil
    var starterPackBought: Bool? = nil
    var paid: Bool? = nil

    var doubled: Set<String> { Set(doubledPacks ?? []) }
    func isFirst(_ pack: GoldPack) -> Bool { GoldStore.isFirst(pack, doubled: doubled) }

    func count(_ kind: BoxKind) -> Int { boxes[kind.rawValue] ?? 0 }
}

struct PurchaseDeliveryResult: Sendable {
    var state: StoreState
    var delivered: Bool
    var gold: Int
    var passTiers: Int = 0
}

struct PurchaseReceipt: Sendable {
    var transactionID: String
    var originalID: String
    var jws: String
}

struct BoxOpening: Sendable {
    var kind: BoxKind
    var results: [BoxResult]
    var state: StoreState
    var completed: [ArtifactCollection]
}

struct QuickSale: Sendable {
    var state: StoreState
    var cash: Int
    var sold: [ArtifactItem]
}

enum StoreError: Error, Equatable, LocalizedError, Sendable {
    case notEnoughGold(missing: Int), noBox, paidBoxesUnavailable, alreadyOwned, alreadyBought, unknownItem, offline
    var errorDescription: String? {
        switch self {
        case .notEnoughGold(let n): return "You need \(n) more gold."
        case .noBox: return "You have no box of that kind."
        case .paidBoxesUnavailable: return "Paid boxes are not offered where you are."
        case .alreadyOwned: return "You already have this."
        case .alreadyBought: return "You have already bought this."
        case .unknownItem: return "That item is not in the store."
        case .offline: return "You are offline. Your gold is safe on the server; spending and rewards need a connection."
        }
    }
}

enum StoreOffer: Sendable {
    case deal(id: String, price: Int)
    case limited(id: String, price: Int)
    case itemSet(id: String)
    case starter
}

protocol StoreService: Sendable {
    func state() async -> StoreState
    func deliver(_ item: PurchaseItem, transactionID: String) async throws -> PurchaseDeliveryResult
    func revoke(transactionID: String) async -> StoreState
    func buyBoxBundle(_ bundleID: String, paidBoxesAllowed: Bool) async throws -> StoreState
    func buyCosmetic(_ id: String, owned: Set<String>) async throws -> StoreState
    func buyAvatar(_ id: String, owned: Set<String>) async throws -> StoreState
    func buyOffer(_ offer: StoreOffer, owned: Set<String>, paidBoxesAllowed: Bool) async throws -> StoreState
    func spendGold(_ amount: Int) async throws -> StoreState
    func openBoxes(_ kind: BoxKind, count: Int, owned: Set<String>, paidBoxesAllowed: Bool) async throws -> BoxOpening
    func grant(boxes: [BoxKind], gold: Int) async -> StoreState
    func grantCard(defID: String, roll: Double) async -> StoreState
    func quickSell(itemIDs: [String], priceLevel: Double) async throws -> QuickSale
    func giveAway(itemID: String) async throws -> StoreState
    func receiveGift(_ item: ArtifactItem) async -> (state: StoreState, completed: [ArtifactCollection])
}

struct AuctionsSnapshot: Sendable {
    var auctions: [Auction]
    var state: StoreState
    var now: Double
    var names: [String: String]
    var settled: [AuctionSettlement]
    var server: ServerStoreSnapshot? = nil
    var couldNotLoad = false
}

protocol AuctionService: Sendable {
    func refresh(cash: Int, priceLevel: Double) async -> AuctionsSnapshot
    func placeBid(auctionID: String, amount: Int, cash: Int, key: String) async throws -> AuctionsSnapshot
    func setLimit(auctionID: String, limit: Int, cash: Int, key: String) async throws -> AuctionsSnapshot
    func buyNow(auctionID: String, cash: Int, key: String) async throws -> AuctionsSnapshot
    func list(itemID: String, startPrice: Int, reserve: Int?, buyNow: Int?, duration: AuctionDuration, key: String) async throws -> AuctionsSnapshot
    func cancel(auctionID: String, key: String) async throws -> AuctionsSnapshot
}

enum StoreBackend {
    static func make() -> (store: any StoreService, auctions: any AuctionService, server: ServerStore?, vault: GoldVault) {
        let vault = GoldVault()
        if let online = OnlineBackend.shared as? SupabaseOnlineService {
            let auctions = SupabaseAuctionService(online: online, level: { @MainActor () -> Double in StoreSession.shared.priceLevel })
            return (LocalStoreService(vault: vault), auctions, ServerStore(online: online), vault)
        }
        return (LocalStoreService(vault: vault), MockAuctionService(vault: vault), nil, vault)
    }
}

enum StoreGate {
    private static let storefrontKey = "store.storefront"
    private static let rulesKey = "store.storefrontRules"

    static var storefront: String? {
        get { UserDefaults.standard.string(forKey: storefrontKey) }
        set { UserDefaults.standard.set(newValue, forKey: storefrontKey) }
    }

    static var rules: [StorefrontRule] {
        get {
            guard let data = UserDefaults.standard.data(forKey: rulesKey), let held = try? JSONDecoder().decode([StorefrontRule].self, from: data) else { return StorefrontRules.bundled }
            return held
        }
        set { UserDefaults.standard.set(try? JSONEncoder().encode(newValue), forKey: rulesKey) }
    }

    static func refreshStorefront() async {
        if let code = await Storefront.current?.countryCode { storefront = code.uppercased() }
        guard let online = OnlineBackend.shared as? SupabaseOnlineService else { return }
        if let held = try? await online.storefrontRules() { rules = held }
        if let storefront { try? await online.setStorefront(storefront) }
    }

    static func access(countryCode: String?) -> StoreAccess.Access {
        guard let storefront else { return StoreAccess.access(adultConfirmed: true, countryCode: countryCode) }
        return .open(paidBoxes: StorefrontRules.rule(storefront, in: rules).paidBoxes)
    }

    static var paidBoxesAllowed: Bool { access(countryCode: nil) == .open(paidBoxes: true) }

    static var lookTradeAllowed: Bool { StorefrontRules.rule(storefront, in: rules).lookTrade }
}
