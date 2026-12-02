import SwiftUI
import Countries

struct GalleryStartupCardSample: View {
    @Environment(GameStore.self) private var store
    @State private var progress = 0.62
    @State private var open = false

    var body: some View {
        if let cur = store.engine?.homeCurrency {
            VStack(spacing: MB.Space.l) {
                StartupObjectCard(model: model(cur), isOpen: open, toggle: { open.toggle() }) {
                    Text("Panel").mbText(.caption, color: MB.inkSoft)
                }
                Button("Play") { withAnimation(MBMotion.resolved(.gauge)) { progress = 1 } }
                    .buttonStyle(MBSecondaryButtonStyle(size: .small))
            }
            .padding(MB.Space.page)
        }
    }

    private func model(_ cur: Currency) -> StartupCardModel {
        let done: Bool = progress >= 1
        return StartupCardModel(id: 0, name: "Sample startup", tradeKey: "startup", productLine: "App \u{00B7} Seed \u{00B7} 60% yours", worth: 120_000, cash: 48_000,
                                currency: cur, progress: progress, phaseWord: done ? "Ready" : "Building", runwayWeeks: done ? 12 : 6, ready: done,
                                live: false, raising: false, escrowStages: 1)
    }
}

@MainActor enum GalleryEmpireStartups {
    static let entries: [GalleryEntry] = [
        GalleryEntry(id: "startup-card", title: "Startup card", note: "Build gauge, runway pill and escrow ring; Play finishes the product.", changesGame: false,
                     run: { s, _ in s.selectTab(.projects); s.push(.galleryEmpire("startup-card")) })
    ]

    @ViewBuilder static func sample(_ id: String) -> some View {
        GalleryStartupCardSample()
    }
}
