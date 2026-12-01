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
            VStack(alignment: .leading, spacing: Theme.Space.s) {
                StoreBand(title: title, tint: StoreColors.violet)
                LazyVGrid(columns: [GridItem(.flexible(), spacing: Theme.Space.s), GridItem(.flexible())], spacing: Theme.Space.s) {
                    ForEach(items) { (i: MBSkinItem) in tile(i, owned: owned.contains(i.id)) }
                }
                .padding(.horizontal, Theme.Space.m)
            }
        }
    }

    private func tile(_ i: MBSkinItem, owned: Bool) -> some View {
        let cosmetic: GoldCosmetic? = GoldCosmetics.cosmetic(i.id)
        return Button {
            guard let cosmetic else { return }
            StorePurchase.ask(.cosmetic(cosmetic), pending: $pending, onShort: onShort)
        } label: {
            StoreTile(title: i.title, fact: i.rarity.title, tint: i.rarity.color, height: 190) {
                SkinFace(item: i, width: i.kind == .bankCard ? 140 : 90).padding(.top, 6)
            } price: {
                if owned {
                    Text("OWNED").font(.caption.weight(.heavy)).foregroundStyle(.white).frame(maxWidth: .infinity, minHeight: 36)
                } else if let cosmetic {
                    StorePriceBar(gold: StoreRotation.price(cosmetic) ?? 0, minHeight: 36)
                }
            }
            .accessibilityElement(children: .combine)
        }
        .buttonStyle(PressableStyle())
        .disabled(owned)
        .accessibilityIdentifier("skin-" + i.id)
    }
}
