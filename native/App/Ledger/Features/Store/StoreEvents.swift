import SwiftUI
import Simulation

/// The running event: its name with the time left, and its Basic, Premium and Elite boxes with exclusive epic and legendary items.
struct EventBoxesSection: View {
    var paid: Bool
    private let session = StoreSession.shared
    @State private var showInfo = false

    var body: some View {
        let boxes: [EventBox] = session.eventBoxes
        let title: String = boxes.first?.setTitle ?? "Event boxes"
        VStack(alignment: .leading, spacing: Theme.Space.s) {
            StoreBand(title: title, tint: StoreColors.pink, trailing: session.eventsEnd, info: { showInfo = true })
            HStack(alignment: .top, spacing: Theme.Space.s) {
                ForEach(boxes) { (b: EventBox) in
                    NavigationLink { BoxView(kind: b.kind) } label: { EventBoxTile(box: b) }
                        .buttonStyle(PressableStyle())
                        .accessibilityIdentifier("store-event-" + b.kind.rawValue)
                }
            }
            .padding(.horizontal, Theme.Space.m)
        }
        .mbSheet(isPresented: $showInfo, title: "Odds and rules", detent: .full, bleed: true) {
            LootBoxInfoSheet(kind: .eventBasic, others: [.eventPremium, .eventElite])
        }
    }
}

/// One event box: its tier as the title, the event's box picture in the tier's frame, and the price.
struct EventBoxTile: View {
    var box: EventBox

    var body: some View {
        StoreTile(title: box.title, tint: box.tier.tint, ring: box.tier == .elite) {
            BoxPicture(kind: box.kind, size: 96).padding(.top, 6)
        } price: {
            StorePriceBar(gold: box.kind.price, minHeight: 36)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(box.fullTitle + ", " + StoreText.gold(box.kind.price))
    }
}

extension EventTier {
    /// The tile colour of a tier, as on the Basic, Premium and Elite boxes.
    var tint: Color {
        switch self {
        case .basic: return StoreColors.orange
        case .premium: return StoreColors.purple
        case .elite: return StoreColors.red
        }
    }

    /// The frame that tells the tiers apart on the shared event picture: none, silver, gold.
    var frame: Color {
        switch self {
        case .basic: return Color.clear
        case .premium: return Color(hex: 0xD9DEE8)
        case .elite: return StoreColors.yellow
        }
    }
}
