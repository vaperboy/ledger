import SwiftUI
import Observation
import Simulation

enum LookRoute: Hashable {
    case sell(String)
    case listing(String)

    var title: String {
        switch self {
        case .sell: return "Sell a look"
        case .listing: return "Look for sale"
        }
    }
}

struct LookMarketFilter: Equatable {
    var kind: SeasonReward.Kind?
    var query = ""
    var sort: MarketSort = .newest

    func apply(_ all: [LookListing], now: Double) -> [LookListing] {
        let words: String = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let found: [LookListing] = all.filter { (l: LookListing) -> Bool in
            guard l.isLive(at: now), GoldCosmetics.isDrawn(l.look), let item = SeasonRewards.item(l.look) else { return false }
            return (kind == nil || item.kind == kind) && (words.isEmpty || (item.title + " " + item.kindLabel).lowercased().contains(words))
        }
        switch sort {
        case .newest: return found.sorted { $0.createdAt > $1.createdAt }
        case .low: return found.sorted { $0.price < $1.price }
        case .high: return found.sorted { $0.price > $1.price }
        }
    }

    static func kinds(_ all: [LookListing]) -> [SeasonReward.Kind] {
        let present: Set<String> = Set(all.compactMap { (l: LookListing) -> String? in SeasonRewards.item(l.look)?.kind.rawValue })
        return LookTrade.kinds.filter { present.contains($0) }.compactMap { SeasonReward.Kind(rawValue: $0) }
    }
}

@MainActor @Observable
final class LookMarketModel {
    static let shared = LookMarketModel()

    private(set) var read: LookMarketRead?
    private(set) var prices: [String: LookPriceRead] = [:]
    private(set) var unavailable = false
    private(set) var busy = false
    private(set) var problem: String?

    var listings: [LookListing] { read?.listings ?? [] }
    var now: Double { OnlineLink.shared.serverNow.timeIntervalSince1970 }
    var sellable: [LookOwned] { (read?.own ?? []).filter { (o: LookOwned) -> Bool in o.state == "free" || o.state == "held" } }

    func adopt(_ next: LookMarketRead) {
        read = next
        unavailable = false
    }

    func listing(_ id: String) -> LookListing? { listings.first { $0.id == id } }
    func owned(_ look: String) -> LookOwned? { read?.own.first { $0.look == look } }
    func name(_ player: String) -> String { read?.names[player] ?? "A player" }
    func clearProblem() { problem = nil }

    func refresh() async {
        let (data, _): (Data?, String?) = await StoreSession.shared.lookAnswer(quiet: true) { (s: SupabaseOnlineService) in try await s.lookMarket() }
        if let next = decode(LookMarketRead.self, data) { adopt(next) } else { unavailable = read == nil }
    }

    func loadPrice(_ look: String) async {
        let (data, _): (Data?, String?) = await StoreSession.shared.lookAnswer(quiet: true) { (s: SupabaseOnlineService) in try await s.lookPrice(look) }
        if let next = decode(LookPriceRead.self, data) { prices[look] = next }
    }

    func list(_ look: String, price: Int, hours: Int?) async -> Bool {
        let request: String = UUID().uuidString
        return await change { (s: SupabaseOnlineService) in try await s.lookList(look, price: price, hours: hours, request: request) }
    }

    func cancel(_ id: String) async -> Bool {
        let request: String = UUID().uuidString
        return await change { (s: SupabaseOnlineService) in try await s.lookCancel(id, request: request) }
    }

    func buy(_ l: LookListing) async -> Bool {
        guard GoldCosmetics.isDrawn(l.look) else { return false }
        let request: String = UUID().uuidString
        return await change { (s: SupabaseOnlineService) in try await s.lookBuy(l.id, seen: l.price, request: request) }
    }

    func bid(_ l: LookListing, amount: Int) async -> Bool {
        guard GoldCosmetics.isDrawn(l.look) else { return false }
        let request: String = UUID().uuidString
        return await change { (s: SupabaseOnlineService) in try await s.lookBid(l.id, amount: amount, request: request) }
    }

    private func change(_ call: @escaping (SupabaseOnlineService) async throws -> Data) async -> Bool {
        guard !busy else { return false }
        busy = true
        defer { busy = false }
        let (data, why): (Data?, String?) = await StoreSession.shared.lookAnswer(quiet: false, call)
        problem = why
        guard let next = decode(LookMarketRead.self, data) else {
            await refresh()
            return false
        }
        adopt(next)
        return true
    }

    private func decode<T: Decodable>(_ type: T.Type, _ data: Data?) -> T? { data.flatMap { try? JSONDecoder().decode(type, from: $0) } }
}

@MainActor enum LookShelf {
    static func takeOff(_ info: ServerStoreInfo) {
        let gone: Set<String> = LookTrade.gone(listed: info.listedLooks, sold: info.soldLooks, owned: info.cosmetics)
        guard !gone.isEmpty else { return }
        SeasonModel.shared.part(with: gone)
        let worn: AvatarLook = ProfileLocal.shared.avatar
        let left: AvatarLook = undressed(worn, without: gone)
        if left != worn { ProfileLocal.shared.setAvatar(left) }
    }

    static func undressed(_ look: AvatarLook, without gone: Set<String>) -> AvatarLook {
        var left: AvatarLook = look
        if gone.contains("outfit." + look.outfit) { left.outfit = AvatarParts.defaultOutfit }
        if gone.contains("hair." + look.hair) { left.hair = "short" }
        return left
    }
}

private struct OpenLookKey: EnvironmentKey {
    static let defaultValue: (LookRoute) -> Void = { _ in }
}

extension EnvironmentValues {
    var openLook: (LookRoute) -> Void {
        get { self[OpenLookKey.self] }
        set { self[OpenLookKey.self] = newValue }
    }
}
