import SwiftUI
import Simulation

struct SkinFace: View {
    var item: MBSkinItem
    var width: CGFloat

    var body: some View {
        switch item.kind {
        case .bankCard:
            MBBankCard(summary: MBSample.bankCard(amount: 16_307_103), style: .net, skin: MBSkinCatalog.skin(item.id))
                .frame(width: MBBankCard.Size.home.width, height: MBBankCard.Size.home.height)
                .scaleEffect(width / MBBankCard.Size.home.width)
                .frame(width: width, height: width * MBBankCard.Size.home.height / MBBankCard.Size.home.width)
                .allowsHitTesting(false)
        case .screenBackground:
            ZStack {
                RoundedRectangle(cornerRadius: width * 0.1, style: .continuous).fill(item.rarity.color.opacity(0.25))
                if let art = item.art { MBArt(art, contentMode: .fill) }
            }
            .frame(width: width, height: width * 1.4)
            .clipShape(RoundedRectangle(cornerRadius: width * 0.1, style: .continuous))
            .shadow(color: item.rarity.color.opacity(0.5), radius: width * 0.12)
        }
    }
}

struct SkinShelfSection: View {
    @Binding var pending: PendingAction?
    var onShort: (Int) -> Void

    private var sold: [MBSkinItem] {
        (MBSkinCatalog.cards + MBSkinCatalog.backgrounds).filter { (i: MBSkinItem) -> Bool in
            if case .store = i.source { return true }
            return false
        }
    }

    var body: some View {
        let owned: Set<String> = SeasonModel.shared.pass.owned
        VStack(alignment: .leading, spacing: Theme.Space.xl) {
            row("Card skins", sold.filter { $0.kind == .bankCard }, owned: owned)
            row("Backgrounds", sold.filter { $0.kind == .screenBackground }, owned: owned)
        }
    }

    @ViewBuilder private func row(_ title: String, _ items: [MBSkinItem], owned: Set<String>) -> some View {
        if !items.isEmpty {
            VStack(alignment: .leading, spacing: MB.Space.s) {
                StoreSectionHeader(title: title)
                LazyVGrid(columns: [GridItem(.flexible(), spacing: MB.Space.gutter), GridItem(.flexible())], spacing: MB.Space.gutter) {
                    ForEach(items) { (i: MBSkinItem) in tile(i, owned: owned.contains(i.id)) }
                }
            }
        }
    }

    private func tile(_ i: MBSkinItem, owned: Bool) -> some View {
        let cosmetic: GoldCosmetic? = GoldCosmetics.cosmetic(i.id)
        return StoreCard(name: i.title, fact: i.rarity.title, rarity: i.rarity,
                         price: cosmetic.map { (c: GoldCosmetic) -> StorePricePill in StorePricePill(gold: StoreRotation.price(c) ?? 0) },
                         owned: owned,
                         action: {
                             guard !owned, let cosmetic else { return }
                             StorePurchase.ask(.cosmetic(cosmetic), pending: $pending, onShort: onShort)
                         }) {
            SkinFace(item: i, width: i.kind == .bankCard ? 140 : 90)
        }
        .accessibilityIdentifier("skin-" + i.id)
    }
}
