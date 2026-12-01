import SwiftUI
import Businesses
import Simulation

enum OnlineDirectoryCache {
    nonisolated(unsafe) static var players: [PlayerProfile] = []
    /// True when the directory comes from the real server, so empty means no players rather than sample fallback.
    nonisolated(unsafe) static var live = false

    static func refresh(from service: any OnlineService) async {
        if let mock = service as? MockOnlineService {
            live = false
            players = await mock.visibleDirectory()
            await StartupMarketStore.shared.attach(mock)
        } else {
            // A real server: only real players are shown; the sample roster stays an offline-only stand-in.
            live = true
            players = ((try? await service.searchPlayers(query: "")) ?? []).filter { !FakePlayers.isFake(ownerID: $0.id) }
            await StartupMarketStore.shared.attach(OnlineBackend.standIn)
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

struct PlayerProfileByCode: View {
    var code: String
    @Environment(OnlineSession.self) private var online
    @State private var id: String?
    @State private var failed = false

    var body: some View {
        Group {
            if let id {
                PlayerProfileView(playerID: id)
            } else if failed {
                VStack(spacing: Theme.Space.s) {
                    Text("Could not find this player. Check your connection and try again.").textStyle(.body, tint: Theme.inkSoft).multilineTextAlignment(.center)
                    Button("Try again") { MBHaptics.play(.tick); Task { await find() } }
                        .buttonStyle(SecondaryButtonStyle(size: .compact))
                }
                .padding(Theme.Space.page).frame(maxWidth: .infinity, maxHeight: .infinity)
                .ledgerBackground()
                .appScreen(title: "Player", subtitle: "")
            } else {
                ProgressView().tint(Theme.inkSoft).frame(maxWidth: .infinity, maxHeight: .infinity)
                    .ledgerBackground()
                    .appScreen(title: "Player", subtitle: "")
            }
        }
        .task { await find() }
    }

    private func find() async {
        failed = false
        do { id = try await online.service.profile(code: code).id } catch { failed = true }
    }
}

enum OnlineWiring {
    @MainActor static func install(events: MBEventCenter) {
        OnlineLink.shared.attach(events)
        SupplyMarketPlayersSource.provider = OnlinePlayersAdapter()
        // With a server, suppliers are the players on it; the device market stays behind it for playing offline.
        if let server = OnlineBackend.shared as? SupabaseOnlineService, !(SupplyMarketStore.shared.service is SupabaseSupplyMarketService) {
            SupplyMarketStore.shared.service = SupabaseSupplyMarketService(online: server)
        }
        // Startups funded by players live on the server too; the device market answers while no player is signed in.
        if let server = OnlineBackend.shared as? SupabaseOnlineService, !(StartupMarketStore.shared.service is SupabaseStartupMarketService) {
            StartupMarketStore.shared.service = SupabaseStartupMarketService(online: server)
        }
        JointVentureCoordinator.shared.attach(OnlineBackend.shared)
    }
}
