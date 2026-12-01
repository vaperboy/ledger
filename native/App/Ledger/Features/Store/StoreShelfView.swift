import SwiftUI
import Simulation

/// Extra save slots, always on sale for gold. Cosmetics are sold from the daily shelf on the Store page.
struct StoreShelfView: View {
    @Environment(\.dismiss) private var dismiss
    private let session = StoreSession.shared
    @State private var pending: PendingAction?
    @State private var shortOfGold = false
    @State private var shortNeed = 0

    var body: some View {
        let owned: Set<String> = SeasonModel.shared.pass.owned
        PhonePageScroll(spacing: Theme.Space.xl) {
            VStack(alignment: .leading, spacing: Theme.Space.s) {
                StoreBand(title: "Save slots", tint: StoreColors.violet)
                LazyVGrid(columns: [GridItem(.flexible(), spacing: Theme.Space.s), GridItem(.flexible())], spacing: Theme.Space.s) {
                    ForEach(Self.slots) { (c: GoldCosmetic) in
                        slotTile(c, owned: owned.contains(c.id), blocked: Self.isLockedSlot(c, owned: owned))
                    }
                }
                .id(session.priceVersion)
                .padding(.horizontal, Theme.Space.m)
            }
            SkinShelfSection(pending: $pending, onShort: { (price: Int) in shortNeed = price; shortOfGold = true })
            NavigationLink { PhonePageScroll(spacing: 14) { SaveSlotsView() }.appScreen(title: "Save slots", subtitle: "Your careers") } label: {
                Text("Open your saved careers").textStyle(.body, tint: Theme.accent, weight: .semibold).frame(minHeight: 44)
            }
            .buttonStyle(PressableStyle())
            .padding(.horizontal, Theme.Space.m)
            .accessibilityIdentifier("shelf-look")
        }
        .appScreen(title: "Save slots", subtitle: "Bought with gold")
        .mbConfirm($pending)
        .mbSheet(isPresented: $shortOfGold, title: "Not enough gold", detent: .fit) {
            ShortOfGoldCard(needed: shortNeed, onPacks: { shortOfGold = false; dismiss() })
        }
        .task { await session.load() }
    }

    static var slots: [GoldCosmetic] { GoldCosmetics.storeItems.filter { $0.item.kind == .saveSlot } }

    /// Slots are bought in order.
    static func isLockedSlot(_ c: GoldCosmetic, owned: Set<String>) -> Bool {
        guard let i = slots.firstIndex(where: { $0.id == c.id }), i > 0 else { return false }
        return !owned.contains(slots[i - 1].id)
    }

    private func slotTile(_ c: GoldCosmetic, owned: Bool, blocked: Bool) -> some View {
        Button { StorePurchase.ask(.cosmetic(c), pending: $pending, onShort: { (price: Int) in shortNeed = price; shortOfGold = true }) } label: {
            StoreTile(title: c.item.title, fact: "+1 saved game", tint: StoreColors.violet, height: 190) {
                StoreItemPicture(name: "saveSlot." + c.id, symbol: "square.stack.3d.up.fill", size: 110).padding(.top, 6)
            } price: {
                if owned {
                    Text("OWNED").font(.caption.weight(.heavy)).foregroundStyle(.white).frame(maxWidth: .infinity, minHeight: 36)
                } else if blocked {
                    Text("BUY THE ONE BEFORE").font(.caption2.weight(.heavy)).foregroundStyle(.white.opacity(0.85)).frame(maxWidth: .infinity, minHeight: 36)
                } else {
                    StorePriceBar(gold: StoreRotation.price(c) ?? 0, minHeight: 36)
                }
            }
            .accessibilityElement(children: .combine)
        }
        .buttonStyle(PressableStyle())
        .disabled(owned || blocked)
    }
}
