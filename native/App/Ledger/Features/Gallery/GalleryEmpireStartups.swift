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
    private static func entry(_ id: String, _ title: String, _ note: String) -> GalleryEntry {
        GalleryEntry(id: id, title: title, note: note, changesGame: false,
                     run: { s, _ in s.selectTab(.projects); s.push(.galleryEmpire(id)) })
    }

    static let entries: [GalleryEntry] = [
        entry("startup-card", "Startup card", "Build gauge, runway pill and escrow ring; Play finishes the product."),
        entry("startup-escrow", "Escrow track", "Milestones release from 0 to 2 on Play."),
        entry("startup-ticket", "Order ticket", "Hold to invest; Refuse makes the next hold fail."),
    ]

    @ViewBuilder static func sample(_ id: String) -> some View {
        switch id {
        case "startup-escrow": ScrollView { EscrowSample().padding(MB.Space.l) }.accessibilityIdentifier("gallery-startup-escrow")
        case "startup-ticket": ScrollView { TicketSample().padding(MB.Space.l) }.accessibilityIdentifier("gallery-startup-ticket")
        default: GalleryStartupCardSample()
        }
    }
}

private struct EscrowSample: View {
    @State private var milestones = 0

    private let stages: [EscrowTrack.Stage] = [
        .init(id: 0, name: "The startup opens", value: 1, releases: "Releases \u{00A3}40k", soFar: "\u{00A3}40k in so far"),
        .init(id: 1, name: "It makes its first sales", value: 0.8, releases: "Releases \u{00A3}60k", soFar: "\u{00A3}48k in so far"),
        .init(id: 2, name: "It makes its first profit", value: 0.3, releases: "Releases \u{00A3}80k", soFar: "\u{00A3}24k in so far"),
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.l) {
            EscrowTrack(stages: stages, milestones: milestones, seenKey: nil, onInfo: nil)
            Button("Play") { milestones = 2 }
                .buttonStyle(MBSecondaryButtonStyle(size: .regular))
                .accessibilityIdentifier("gallery-escrow-play")
            Button("Reset") { milestones = 0 }
                .buttonStyle(MBQuietButtonStyle())
        }
    }
}

private struct TicketSample: View {
    @State private var amount = 2_000.0
    @State private var phase: MBOrderPhase = .idle
    @State private var refuse = false

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.l) {
            MBOrderTicket(
                subject: "Brightloop",
                crest: nil,
                caption: "Seed stage \u{00B7} 3 of 5 funded",
                amount: $amount,
                range: 500...5_000,
                step: 100,
                marks: [],
                currencyCode: "GBP",
                lines: [
                    .init(id: "own", label: "You own", amount: nil, text: "1.60%"),
                    .init(id: "escrow", label: "Held in escrow until", amount: nil, text: "The startup opens"),
                    .init(id: "cash", label: "Your cash after", amount: 18_000 - amount, text: nil),
                ],
                holdTitle: "Hold to invest",
                doneTitle: "Invested",
                tone: .gold,
                phase: $phase
            ) {
                try? await Task.sleep(for: .milliseconds(800))
                return refuse ? .refused("This stage is full.") : .filled("Invested \u{00A3}2,000 in Brightloop.")
            }
            Button("Refuse") { refuse = true }
                .buttonStyle(MBSecondaryButtonStyle(size: .regular))
                .accessibilityIdentifier("gallery-ticket-refuse")
        }
        .overlayPreferenceValue(CenterSheetFooterKey.self, alignment: .bottom) { (footer: AnyView?) in
            if let footer { footer }
        }
    }
}
