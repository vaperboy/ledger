import SwiftUI
import Businesses
import Simulation

enum OnlineDirectoryCache {
    nonisolated(unsafe) static var players: [PlayerProfile] = []
    nonisolated(unsafe) static var live = false

    static func refresh(from service: any OnlineService) async {
        if let mock = service as? MockOnlineService {
            live = false
            players = await mock.visibleDirectory()
            await StartupMarketStore.shared.attach(mock)
        } else {
            live = true
            players = ((try? await service.searchPlayers(query: "")) ?? []).filter { !FakePlayers.isFake(ownerID: $0.id) }
        }
    }

    static func playerCompanies() -> [RealCompany] {
        players.flatMap { (p: PlayerProfile) -> [RealCompany] in
            (p.companies ?? []).map { (c: OnlineCompany) -> RealCompany in
                let size: Double
                switch c.health { case .thriving: size = 1.3; case .growing: size = 1.1; case .steady: size = 1; case .struggling: size = 0.7; case .new: size = 0.6 }
                return RealCompany(name: c.name, owner: p.displayName, trade: c.trade, city: c.city, countryCode: c.countryCode, size: size)
            }
        }
    }
}

extension GameStore {
    @MainActor func syncPlayerCompanies() {
        whenIdle { [weak self] in
            let list = OnlineDirectoryCache.playerCompanies()
            guard !list.isEmpty else { return }
            _ = self?.act { $0.setPlayerCompanies(list) }
        }
    }
}

struct OnlinePlayersAdapter: SupplyMarketPlayers {
    func players() -> [SupplyMarketPlayer] {
        OnlineDirectoryCache.players.map { p in
            let company: OnlineCompany? = p.companies?.first
            return SupplyMarketPlayer(ownerID: p.id, ownerName: p.displayName, profileCode: p.code,
                                      companyName: company?.name ?? "\(p.displayName) Supplies", tradeID: company?.trade ?? "",
                                      city: company?.city ?? "", region: p.countryCode, linkKey: p.id, isFriend: p.relation == .friend, country: p.countryCode)
        }
    }
}

enum OnlineWiring {
    @MainActor static func install(events: MBEventCenter) {
        OnlineLink.shared.attach(events)
        SupplyMarketPlayersSource.provider = OnlinePlayersAdapter()
        if let server = OnlineBackend.shared as? SupabaseOnlineService, !(SupplyMarketStore.shared.service is SupabaseSupplyMarketService) {
            SupplyMarketStore.shared.service = SupabaseSupplyMarketService(online: server)
        }
        if let server = OnlineBackend.shared as? SupabaseOnlineService, !(StartupMarketStore.shared.service is SupabaseStartupMarketService) {
            StartupMarketStore.shared.service = SupabaseStartupMarketService(online: server)
        }
        JointVentureCoordinator.shared.attach(OnlineBackend.shared)
    }
}
