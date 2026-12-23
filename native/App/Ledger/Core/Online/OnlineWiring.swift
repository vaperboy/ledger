import SwiftUI
import Businesses
import Simulation

enum OnlineDirectoryCache {
    nonisolated(unsafe) static var players: [PlayerProfile] = []
    nonisolated(unsafe) static var live = false

    static func refresh(from service: any OnlineService) async {
        if service is MockOnlineService {
            live = false
            players = []
        } else {
            live = true
            players = ((try? await service.searchPlayers(query: "")) ?? [])
        }
    }

    static func playerCompanies() -> [RealCompany] {
        players.flatMap { (p: PlayerProfile) -> [RealCompany] in
            (p.companies ?? []).map { (c: OnlineCompany) -> RealCompany in
                let size: Double
                switch c.health { case .thriving: size = 1.3; case .healthy: size = 1.1; case .tight: size = 0.9; case .struggling: size = 0.7; case .fresh, .setup: size = 0.6 }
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

enum OnlineWiring {
    @MainActor static func install(events: MBEventCenter) {
        OnlineLink.shared.attach(events)
        if OnlineBackend.shared is SupabaseOnlineService { AwaySources.current = ServerAwaySource(service: OnlineBackend.shared) }
        JointVentureCoordinator.shared.attach(OnlineBackend.shared)
    }
}
