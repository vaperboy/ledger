import SwiftUI

struct MarketStripLoader: View {
    var id: String
    var money: (Double) -> String
    var fallback: MarketStripRead? = nil
    var found: Binding<Double?>? = nil
    var load: @MainActor () async throws -> MarketStats?
    var read: (MarketStats) -> MarketStripRead?
    @Environment(OnlineSession.self) private var online: OnlineSession?
    @State private var stats: MarketStats?
    @State private var failed = false

    var body: some View {
        let server: MarketStripRead? = stats.flatMap(read)
        let shown: MarketStripRead? = (stats?.price == nil ? fallback : nil) ?? server
        VStack(alignment: .leading, spacing: 0) {
            if let shown {
                MarketStrip(read: shown, money: money)
            } else if failed {
                Text("The market price is not available yet.").mbText(.caption, color: MB.inkSoft)
            } else if online?.isSignedIn == true {
                Text("Looking up the market price").mbText(.caption, color: MB.inkSoft)
            }
        }
        .onChange(of: shown?.price, initial: true) { _, price in
            found?.wrappedValue = price
        }
        .task(id: id) {
            guard online?.isSignedIn == true else { return }
            do {
                stats = try await load()
                failed = stats == nil
            } catch {
                failed = true
            }
        }
    }
}
