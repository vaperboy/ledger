import SwiftUI
import Simulation

/// The running event: its name with the time left, and its Basic, Premium and Elite boxes with exclusive epic and legendary items.
struct EventBoxesSection: View {
    var boxes: [EventBox]
    var ends: Date?
    var open: (BoxKind) -> Void
    @State private var showInfo = false

    var body: some View {
        if !boxes.isEmpty {
            VStack(alignment: .leading, spacing: MB.Space.s) {
                StoreSectionHeader(title: boxes.first?.setTitle ?? "Event boxes", ends: ends, info: { showInfo = true })
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: MB.Space.gutter), count: 3), spacing: MB.Space.gutter) {
                    ForEach(boxes) { (b: EventBox) in
                        EventBoxTile(box: b) { open(b.kind) }
                            .accessibilityIdentifier("store-event-" + b.kind.rawValue)
                    }
                }
            }
            .mbSheet(isPresented: $showInfo, title: "Odds and rules", detent: .full, bleed: true) {
                LootBoxInfoSheet(kind: .eventBasic, others: [.eventPremium, .eventElite])
            }
        }
    }
}

/// One event box: its tier as the title, the event's box picture and the price, edged by its tier.
struct EventBoxTile: View {
    var box: EventBox
    var open: () -> Void

    var body: some View {
        StoreCard(name: box.title, edge: box.tier.edge, flat: true, price: StorePricePill(gold: box.kind.price), action: open) {
            BoxPicture(kind: box.kind, size: 80)
        }
        .accessibilityLabel(box.fullTitle + ", " + StoreText.gold(box.kind.price))
    }
}

extension EventTier {
    /// The edge that tells the tiers apart on the shared event picture: none, silver, gold.
    var edge: Color? {
        switch self {
        case .basic: return nil
        case .premium: return MBRarity.common.vivid
        case .elite: return MBRarity.legendary.vivid
        }
    }
}
