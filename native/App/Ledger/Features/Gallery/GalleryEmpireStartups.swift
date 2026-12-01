import SwiftUI

struct GalleryEmpireStartups: View {
    var id: String

    var body: some View {
        ScrollView {
            switch id {
            case "startup-escrow": EscrowSample()
            default: TicketSample()
            }
        }
        .padding(MB.Space.l)
        .accessibilityIdentifier("gallery-\(id)")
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
    }
}
