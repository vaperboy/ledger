import SwiftUI

extension SupabaseOnlineService {
    func foundersWall() async throws -> [String] {
        try JSONDecoder().decode([String].self, from: try await rpcData("founders_wall", read: true))
    }
}

struct FoundersWallPage: View {
    var subtitle: String
    @Environment(OnlineSession.self) private var online
    @State private var names: [String]?
    @State private var failure: String?

    var body: some View {
        MBTaskPage(title: "Founders' wall", subtitle: subtitle) {
            VStack(alignment: .leading, spacing: MB.Space.m) {
                Text("The players who bought the Founder's Edition, the newest last.").mbText(.body)
                    .fixedSize(horizontal: false, vertical: true)
                if let failure {
                    MBEmptyState.error(title: failure, retry: { Task { await load() } })
                } else if let names {
                    if names.isEmpty {
                        Text("No names on the wall yet.").mbText(.caption, color: MB.inkSoft)
                    } else {
                        VStack(alignment: .leading, spacing: MB.Space.s) {
                            ForEach(Array(names.enumerated()), id: \.offset) { (_: Int, name: String) in
                                Text(name).mbText(.name).frame(maxWidth: .infinity, alignment: .leading)
                            }
                        }
                        .mbCard()
                        .accessibilityIdentifier("founders-wall-names")
                    }
                } else {
                    MBSkeletonCard(kind: .half)
                }
            }
        }
        .task { await load() }
    }

    private func load() async {
        failure = nil
        guard let server = online.service as? SupabaseOnlineService else {
            names = []
            return
        }
        do { names = try await server.foundersWall() } catch { failure = OnlineWords.friendly(error) }
    }
}
