import SwiftUI
import Simulation

struct AdminSeason: Decodable, Equatable, Sendable {
    var start: String
    var usual: String
    var season: Int
    var days: Int
}

extension SupabaseOnlineService {
    func adminSeasonStart() async throws -> AdminSeason {
        try JSONDecoder().decode(AdminSeason.self, from: try await rpcData("admin_season_start", read: true))
    }

    func adminSetSeasonStart(_ date: String) async throws -> AdminSeason {
        try JSONDecoder().decode(AdminSeason.self, from: try await rpcData("admin_set_season_start", ["p_date": date]))
    }
}

struct AdminSeasonSection: View {
    @Binding var pending: PendingAction?
    @Environment(OnlineSession.self) private var online
    @State private var current: AdminSeason?
    @State private var date = ""
    @State private var failure: String?

    private var valid: Bool { date.count == 10 && SeasonCatalog.eraDay(date) != nil }

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            AdminHeading(title: "Season 1 start", note: "The day Season 1 begins, 00:00 UTC. Every season lasts \(current?.days ?? SeasonPass.seasonDays) days after it.")
            if let current {
                AdminCard {
                    VStack(alignment: .leading, spacing: MB.Space.xxs) {
                        Text(current.start).mbText(.cardTitle, color: MB.ink).monospacedDigit()
                        Text("Season \(current.season) now. Usual start \(current.usual).").mbText(.caption, color: MB.inkSoft)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            MBField(text: $date, placeholder: "New start, like 2027-01-01")
                .accessibilityIdentifier("admin-season-date")
            Button("Set start") {
                let next: String = date
                pending = PendingAction(title: "Start Season 1 on \(next)?", message: "The season number, its end and the days left change for every player.",
                                        button: "Change", destructive: false, alwaysAsk: true) {
                    Task { await save(next) }
                }
            }
            .buttonStyle(MBSecondaryButtonStyle(size: .small))
            .disabled(!valid)
            .accessibilityIdentifier("admin-season-set")
            if let failure { Text(failure).mbText(.caption, color: MB.loss) }
        }
        .task { await load() }
    }

    private func load() async {
        guard let server = online.service as? SupabaseOnlineService else { return }
        do { current = try await server.adminSeasonStart() } catch { failure = OnlineWords.friendly(error) }
    }

    private func save(_ next: String) async {
        guard let server = online.service as? SupabaseOnlineService else { return }
        do {
            current = try await server.adminSetSeasonStart(next)
            date = ""
            failure = nil
            await StoreSession.shared.load()
        } catch {
            failure = OnlineWords.friendly(error)
        }
    }
}
