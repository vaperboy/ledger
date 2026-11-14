import Foundation
import Businesses
import Simulation

/// The auction house as the server sends it. Prices are game money; the app shows them in the player's own currency.
struct ServerAuctionHouse: Decodable, Sendable {
    struct Bid: Decodable, Sendable { var bidder: String; var amount: Int; var at: Double }
    struct Row: Decodable, Sendable {
        var id: String
        var defID: String
        var serial: Int
        var seller: String
        var startPrice: Int
        /// Only the seller is told the reserve; others learn whether there is one and whether it is met.
        var reserve: Int?
        var hasReserve: Bool
        var reserveMet: Bool
        var buyNow: Int?
        var startsAt: Double
        var endsAt: Double
        var durationHours: Int
        var extensions: Int
        var status: String
        var soldFor: Int?
        var minimumBid: Int
        var bids: [Bid]
    }
    /// A result not shown yet: the viewer sold, won, or was top bidder when the reserve was not met.
    struct Notice: Decodable, Sendable {
        var auctionID: String
        var role: String
        var status: String
        var price: Int
        var fee: Int
        var completed: [String]
        var defID: String
        var serial: Int
        var seller: String
        var winner: String?
    }
    var now: Double
    var me: String
    var auctions: [Row]
    var names: [String: String]
    var settled: [Notice]
}

/// Messages for the auction refusals of the server.
enum AuctionWireText {
    static func message(_ key: String) -> String {
        switch key {
        case "auction_level": return "Auctions open at level \(FeatureUnlocks.unlockLevel(.auctions))."
        case "auction_limit": return "You have as many auctions and bids running as you can. Wait for some to end."
        case "auction_bound": return "This piece is bound to your account and cannot be sold."
        case "auction_value": return "No price or bid can be above three times the market value."
        case "auction_low": return "That is below the lowest bid now."
        case "auction_cash": return "You do not have enough cash for that, counting the bids you lead."
        case "auction_no_buy_now": return "This piece cannot be bought outright now."
        default: return "That did not work. Try again."
        }
    }
}

/// Turns the server's game money into the player's money and back, and the server's answer into the app's auctions.
enum AuctionWire {
    static func local(_ gameMoney: Int, _ level: Double) -> Int { Int((Double(gameMoney) * level).rounded()) }

    static func game(_ local: Int, _ level: Double) -> Int { level > 0 ? Int((Double(local) / level).rounded(.up)) : local }

    /// Market value of a piece in game money, the same figure the server checks prices against.
    static func value(defID: String) -> Int {
        guard let r = ArtifactCatalog.def(defID)?.rarity else { return 0 }
        return Int(GoldValue.gameMoney(gold: GoldPrices.artifactValue(r)).rounded())
    }

    /// Splits "defID#serial".
    static func piece(_ itemID: String) -> (defID: String, serial: Int)? {
        guard let cut = itemID.lastIndex(of: "#"), let serial = Int(itemID[itemID.index(after: cut)...]) else { return nil }
        return (String(itemID[..<cut]), serial)
    }

    static func auctions(_ h: ServerAuctionHouse, level: Double) -> [Auction] {
        func who(_ id: String) -> String { id == h.me ? GoldVault.meID : id }
        var book = AuctionBook(me: GoldVault.meID)
        for r in h.auctions {
            let i: Int = book.addOther(item: ArtifactItem(defID: r.defID, serial: r.serial), seller: who(r.seller), startPrice: local(r.startPrice, level),
                                       reserve: nil, buyNow: r.buyNow.map { local($0, level) }, duration: AuctionDuration(rawValue: r.durationHours) ?? .sixHours,
                                       startsAt: r.startsAt, endsAt: r.endsAt)
            book.auctions[i].id = r.id
            book.auctions[i].bids = r.bids.map { (b: ServerAuctionHouse.Bid) -> AuctionBid in AuctionBid(bidder: who(b.bidder), amount: local(b.amount, level), at: b.at) }
            book.auctions[i].extensions = r.extensions
            book.auctions[i].status = Auction.Status(rawValue: r.status) ?? .live
            book.auctions[i].soldFor = r.soldFor.map { local($0, level) }
            // Bidders see only whether the reserve is met, so a stand-in reserve gives the same answer on the phone.
            if let reserve = r.reserve { book.auctions[i].reserve = local(reserve, level) }
            else if r.hasReserve { book.auctions[i].reserve = r.reserveMet ? book.auctions[i].currentPrice : Int.max / 4 }
        }
        return book.auctions
    }

    static func settlements(_ h: ServerAuctionHouse, level: Double) -> [AuctionSettlement] {
        func who(_ id: String?) -> String? { id.map { $0 == h.me ? GoldVault.meID : $0 } }
        return h.settled.map { (n: ServerAuctionHouse.Notice) -> AuctionSettlement in
            let mine: Bool = n.role == "seller"
            return AuctionSettlement(auctionID: n.auctionID, item: ArtifactItem(defID: n.defID, serial: n.serial), status: Auction.Status(rawValue: n.status) ?? .unsold,
                                     price: local(n.price, level), fee: local(n.fee, level), seller: mine ? GoldVault.meID : (who(n.seller) ?? ""),
                                     winner: n.role == "winner" ? GoldVault.meID : (n.status == "sold" ? who(n.winner) : nil),
                                     cash: 0, completed: n.completed.compactMap { (id: String) -> ArtifactCollection? in ArtifactCatalog.collection(id) })
        }
    }

    static func names(_ h: ServerAuctionHouse) -> [String: String] {
        var out: [String: String] = h.names
        out.removeValue(forKey: h.me)
        out[GoldVault.meID] = "You"
        return out
    }
}

extension SupabaseOnlineService {
    func auctionHouse() async throws -> Data { try await rpcData("auctions_snapshot") }
    func auctionList(defID: String, serial: Int, start: Int, reserve: Int?, buyNow: Int?, hours: Int, request: String) async throws -> Data {
        try await rpcData("list_auction", ["p_def": defID, "p_serial": serial, "p_start": start, "p_reserve": reserve.map { (v: Int) -> Any in v } ?? NSNull(),
                                           "p_buy_now": buyNow.map { (v: Int) -> Any in v } ?? NSNull(), "p_hours": hours, "p_request": request])
    }
    func auctionBid(_ id: String, amount: Int, cash: Int, request: String) async throws -> Data {
        try await rpcData("place_bid", ["p_auction": id, "p_amount": amount, "p_cash": cash, "p_request": request])
    }
    func auctionBuyNow(_ id: String, cash: Int, request: String) async throws -> Data {
        try await rpcData("buy_now", ["p_auction": id, "p_cash": cash, "p_request": request])
    }
    func auctionCancel(_ id: String, request: String) async throws -> Data { try await rpcData("cancel_auction", ["p_auction": id, "p_request": request]) }
}

/// The last answer and the price level it was read at; reads closer together than a few seconds reuse it.
private actor AuctionWireMemory {
    var level: Double = 1
    var house: ServerAuctionHouse?
    var snapshot: AuctionsSnapshot?
    var at: Double = 0

    func keep(_ h: ServerAuctionHouse, _ s: AuctionsSnapshot, level l: Double) { house = h; snapshot = s; level = l; at = Date().timeIntervalSince1970 }
    func setLevel(_ l: Double) { if l > 0 { level = l } }
    func fresh(within seconds: Double) -> AuctionsSnapshot? { Date().timeIntervalSince1970 - at < seconds ? snapshot : nil }
    func minimum(_ id: String) -> Int? { house?.auctions.first { $0.id == id }?.minimumBid }
}

/// Auctions between players on the server: it holds the pieces, takes the bids and ends the auctions.
struct SupabaseAuctionService: AuctionService {
    let online: SupabaseOnlineService
    /// Local money per unit of game money in the open game.
    let level: @MainActor @Sendable () -> Double
    private let memory = AuctionWireMemory()

    init(online: SupabaseOnlineService, level: @escaping @MainActor @Sendable () -> Double) {
        self.online = online
        self.level = level
    }

    private func currentLevel() async -> Double {
        let l: Double = await level()
        await memory.setLevel(l)
        return await memory.level
    }

    private func read(_ data: Data, level l: Double) async throws -> AuctionsSnapshot {
        guard let h = try? SupabaseWire.makeDecoder().decode(ServerAuctionHouse.self, from: data) else { throw OnlineError.offline }
        let server: ServerStoreSnapshot? = try? ServerStore(online: online).snapshot(data)
        let snap = AuctionsSnapshot(auctions: AuctionWire.auctions(h, level: l), state: server?.state ?? StoreState(), now: h.now,
                                    names: AuctionWire.names(h), settled: AuctionWire.settlements(h, level: l), server: server)
        var kept = snap
        kept.settled = []
        kept.server = nil
        await memory.keep(h, kept, level: l)
        return snap
    }

    func refresh(cash: Int, priceLevel: Double) async -> AuctionsSnapshot {
        await memory.setLevel(priceLevel)
        if let recent = await memory.fresh(within: 4) { return recent }
        if let data = try? await online.auctionHouse(), let snap = try? await read(data, level: await memory.level) { return snap }
        return await memory.snapshot ?? AuctionsSnapshot(auctions: [], state: StoreState(), now: Date().timeIntervalSince1970, names: [:], settled: [])
    }

    func placeBid(auctionID: String, amount: Int, cash: Int) async throws -> AuctionsSnapshot {
        let l: Double = await currentLevel()
        var bid: Int = AuctionWire.game(amount, l)
        // A bid the phone accepted can round a little under the server's lowest bid; it is lifted to that, never further.
        if let least = await memory.minimum(auctionID), bid < least, Double(bid) >= Double(least) * 0.97 { bid = least }
        return try await read(try await online.auctionBid(auctionID, amount: bid, cash: Int(Double(cash) / l), request: UUID().uuidString), level: l)
    }

    func buyNow(auctionID: String, cash: Int) async throws -> AuctionsSnapshot {
        let l: Double = await currentLevel()
        return try await read(try await online.auctionBuyNow(auctionID, cash: Int(Double(cash) / l), request: UUID().uuidString), level: l)
    }

    func list(itemID: String, startPrice: Int, reserve: Int?, buyNow: Int?, duration: AuctionDuration) async throws -> AuctionsSnapshot {
        guard let piece = AuctionWire.piece(itemID) else { throw AuctionError.notYours }
        let l: Double = await currentLevel()
        let cap: Int = AuctionWire.value(defID: piece.defID) * AuctionRules.maxValueMultiple
        func game(_ v: Int) -> Int { cap > 0 ? min(cap, AuctionWire.game(v, l)) : AuctionWire.game(v, l) }
        let start: Int = game(startPrice)
        let res: Int? = reserve.map { max(start, game($0)) }
        let now: Int? = buyNow.map { max(game($0), (res ?? 0), start + 1) }
        let data = try await online.auctionList(defID: piece.defID, serial: piece.serial, start: start, reserve: res, buyNow: now, hours: duration.rawValue,
                                                request: UUID().uuidString)
        return try await read(data, level: l)
    }

    func cancel(auctionID: String) async throws -> AuctionsSnapshot {
        let l: Double = await currentLevel()
        return try await read(try await online.auctionCancel(auctionID, request: UUID().uuidString), level: l)
    }
}
