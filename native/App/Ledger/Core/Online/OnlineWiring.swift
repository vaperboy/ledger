import SwiftUI
import Businesses
import Simulation

enum OnlineDirectoryCache {
    nonisolated(unsafe) static var players: [PlayerProfile] = []
    nonisolated(unsafe) static var live = false
    nonisolated(unsafe) static var shared: [RealCompany]? = nil

    static func refreshShared(from service: any OnlineService, countries: Set<String>) async {
        guard let server = service as? SupabaseOnlineService, !countries.isEmpty else { return }
        var list: [RealCompany] = []
        for code in countries.sorted() {
            guard let found = try? await server.cityCompanies(countryCode: code) else { return }
            list += found.map(\.rival)
        }
        shared = list
    }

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
    var companyCountries: Set<String> { Set(engine?.state.companies.map(\.countryCode) ?? []) }

    @MainActor func syncPlayerCompanies() {
        whenIdle { [weak self] in
            if let shared = OnlineDirectoryCache.shared {
                _ = self?.act { $0.setSharedRivals(shared) }
                return
            }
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
