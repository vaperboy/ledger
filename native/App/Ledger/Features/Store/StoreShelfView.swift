import SwiftUI
import Simulation

struct StoreShelfView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var season = SeasonModel.shared
    private let session = StoreSession.shared
    @State private var pending: PendingAction?
    @State private var shortOfGold = false
    @State private var shortNeed = 0

    var body: some View {
        let owned: Set<String> = season.pass.owned
        MBScroll {
            VStack(spacing: 0) {
                MBRowStack {
                    ForEach(Self.slots) { (c: GoldCosmetic) in
                        slotRow(c, owned: owned.contains(c.id), blocked: Self.isLockedSlot(c, owned: owned))
                    }
                }
            }
            .frame(maxWidth: .infinity)
            .mbCard()
            SkinShelfSection(pending: $pending, onShort: { (price: Int) in shortNeed = price; shortOfGold = true })
            NavigationLink {
                MBScroll { SaveSlotsView() }.mbScreen(title: "Save slots", subtitle: "Your careers", accent: PhoneApp.store.mbAccent)
            } label: {
                Text("Open your saved careers").frame(maxWidth: .infinity)
            }
            .buttonStyle(MBQuietButtonStyle())
            .accessibilityIdentifier("shelf-look")
        }
        .mbScreen(title: "Save slots", accent: PhoneApp.store.mbAccent) { MBGoldPill(id: "shelf", showsPlus: false) }
        .mbConfirm($pending)
        .mbSheet(isPresented: $shortOfGold, title: "Not enough gold", detent: .fit) {
            ShortOfGoldCard(needed: shortNeed, onPacks: {
                shortOfGold = false
                dismiss()
                StorePurchase.afterPopup { StoreFocus.shared.target = "store-gold" }
            })
        }
        .animation(MBMotion.fade, value: owned)
        .task { await session.load() }
    }

    static var slots: [GoldCosmetic] { GoldCosmetics.storeItems.filter { $0.item.kind == .saveSlot } }

    static func isLockedSlot(_ c: GoldCosmetic, owned: Set<String>) -> Bool {
        guard let i = slots.firstIndex(where: { $0.id == c.id }), i > 0 else { return false }
        return !owned.contains(slots[i - 1].id)
    }

    private func slotRow(_ c: GoldCosmetic, owned: Bool, blocked: Bool) -> some View {
        let buyable: Bool = !owned && !blocked
        return Button {
            StorePurchase.ask(.cosmetic(c), pending: $pending, onShort: { (price: Int) in shortNeed = price; shortOfGold = true })
        } label: {
            MBRow(title: c.item.title, subtitle: "+1 saved game") {
                MBArt(.file("saveSlot." + c.id), contentMode: .fit).frame(width: 36, height: 36)
            } trailing: {
                if owned {
                    MBStatusPill(text: "Owned", state: .ok).transition(.opacity)
                } else if blocked {
                    Text("Buy the one before").mbText(.caption, color: MB.inkSoft)
                } else {
                    StorePricePill(gold: StoreRotation.price(c) ?? 0).transition(.opacity)
                }
            }
        }
        .buttonStyle(MBRowButtonStyle())
        .disabled(!buyable)
        .accessibilityIdentifier("slot-" + c.id)
    }
}
