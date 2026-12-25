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
}

extension GameStore {
    var companyCountries: Set<String> { Set(engine?.state.companies.map(\.countryCode) ?? []) }

    @MainActor func refreshRivals(from service: any OnlineService) async {
        await OnlineDirectoryCache.refreshShared(from: service, countries: companyCountries)
        syncPlayerCompanies()
    }

    @MainActor func openRivalPlace(_ placeID: String) {
        let parts = placeID.split(separator: ".").map(String.init)
        guard parts.count > 2 else { return }
        push(.cityPlace(countryCode: parts[0], cityID: parts[1], placeID: placeID))
    }

    @MainActor func syncPlayerCompanies() {
        whenIdle { [weak self] in
            guard let shared = OnlineDirectoryCache.shared else { return }
            _ = self?.act { $0.setSharedRivals(shared) }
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
