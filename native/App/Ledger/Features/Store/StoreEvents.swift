import SwiftUI
import Simulation

struct EventBoxesSection: View {
    var boxes: [EventBox]
    var ends: Date?
    var next: String? = nil
    var open: (BoxKind) -> Void
    @State private var showInfo = false

    var body: some View {
        if !boxes.isEmpty {
            VStack(alignment: .leading, spacing: MB.Space.s) {
                StoreSectionHeader(title: boxes.first?.setTitle ?? "Event boxes", ends: ends, info: { showInfo = true })
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: MB.Space.gutter), count: 3), spacing: MB.Space.gutter) {
                    ForEach(boxes) { (b: EventBox) in
                        EventBoxTile(box: b) { open(b.kind) }
                            .storeShine()
                            .accessibilityIdentifier("store-event-" + b.kind.rawValue)
                    }
                }
                if let next { Text("Next: " + next).mbText(.caption, color: MB.inkSoft).accessibilityIdentifier("store-event-next") }
            }
            .mbSheet(isPresented: $showInfo, title: "Odds and rules", detent: .full, bleed: true) {
                LootBoxInfoSheet(kind: .eventBasic, others: [.eventPremium, .eventElite])
            }
        }
    }
}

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
    var edge: Color? {
        switch self {
        case .basic: return nil
        case .premium: return MBRarity.common.vivid
        case .elite: return MBRarity.legendary.vivid
        }
    }
}
