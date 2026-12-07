import SwiftUI
import Simulation

struct SkinEquipView: View {
    let kind: MBSkinKind

    @Environment(GameStore.self) private var store
    @Environment(\.mbMotion) private var motion
    @ObservedObject private var season = SeasonModel.shared
    @State private var previewID: String?
    @State private var flash = false
    @State private var pending: PendingAction?
    @State private var tryOn: TryOnRequest?
    private let columns: [GridItem] = [GridItem(.flexible(), spacing: MB.Space.gutter), GridItem(.flexible(), spacing: MB.Space.gutter)]

    private var summary: SkinEquipSummary {
        let level: Int = store.engine?.playerLevel.level ?? 1
        return SkinEquipSummary.make(season.pass, level: level, ownsPass: season.premiumSeason != nil)
    }

    var body: some View {
        let s: SkinEquipSummary = summary
        let tiles: [SkinTile] = kind == .bankCard ? s.cards : s.backgrounds
        let equippedID: String = kind == .bankCard ? s.equippedCard : s.equippedBackground
        let shown: SkinTile? = tiles.first { $0.id == (previewID ?? equippedID) } ?? tiles.first { $0.equipped }
        return VStack(spacing: MB.Space.l) {
            preview(shown)
            if let shown { action(shown) }
            LazyVGrid(columns: columns, spacing: MB.Space.gutter) {
                ForEach(tiles) { (t: SkinTile) in tile(t) }
            }
        }
        .mbConfirm($pending)
        .cosmeticTryOn($tryOn, onShort: { (_: Int) in StoreFocus.shared.target = "store-gold"; store.openStore() })
    }

    @ViewBuilder private func preview(_ t: SkinTile?) -> some View {
        Group {
            if kind == .bankCard {
                if let e = store.engine {
                    MBBankCard(summary: HomeSummary.makeNetWorth(e, liveCount: e.state.liveCompanies.count).card, style: .net, skin: MBSkinCatalog.skin(t?.id))
                }
            } else if let t, let r = SeasonRewards.item(t.id) {
                CosmeticScene(reward: r, rarity: t.rarity)
                    .frame(width: 210, height: 300)
                    .clipShape(RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous))
                    .mbRarityFrame(t.rarity)
            } else {
                MBGround(background: MBSkinCatalog.defaultBackground)
                    .frame(width: 210, height: 300)
                    .clipShape(RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous))
            }
        }
        .id(t?.id ?? "")
        .transition(.opacity)
        .mbEdgeFlash(flash ? MB.brass : nil, radius: MB.Radius.card)
        .animation(MBMotion.fade, value: t?.id)
        .accessibilityIdentifier("skin-preview")
    }

    @ViewBuilder private func action(_ t: SkinTile) -> some View {
        VStack(spacing: MB.Space.xs) {
            if let r = SeasonRewards.item(t.id) {
                Button { MBHaptics.play(.tick); tryOn = TryOnRequest(r, rarity: t.rarity) } label: { Text("See it full screen") }
                    .buttonStyle(MBQuietButtonStyle(textOnly: true))
                    .accessibilityIdentifier("skin-full-preview")
            }
            if t.equipped {
                MBSeal(text: "Equipped").mbSealLand(true)
            } else if t.owned {
                Button("Equip") { equip(t) }
                    .buttonStyle(MBPrimaryButtonStyle(size: .regular))
                    .accessibilityIdentifier("skin-equip")
            } else {
                Text("Preview").mbText(.overline, color: MB.brass)
                Text(t.unlockLine).mbText(.caption, color: MB.inkFaint)
            }
        }
        .frame(minHeight: 44)
    }

    private func tile(_ t: SkinTile) -> some View {
        let ratio: CGFloat = kind == .bankCard ? 300.0 / 189.0 : 0.8
        return VStack(alignment: .leading, spacing: MB.Space.xs) {
            Button { previewID = t.id; MBHaptics.play(.tick) } label: {
                ZStack {
                    if let r = SeasonRewards.item(t.id) { CosmeticScene(reward: r, rarity: t.rarity) } else if let art = t.art { MBArt(art) } else { Rectangle().fill(MB.ground) }
                    if !t.owned {
                        MB.shadowInk.opacity(0.5)
                        MBIconView(.lock, size: 22, color: MB.ink)
                    }
                }
                .aspectRatio(ratio, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: MB.Radius.thumb, style: .continuous))
                .mbRarityFrame(t.rarity, radius: MB.Radius.thumb)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier(t.id)
            Text(t.title).mbText(.name)
            Text(t.rarity.title).mbText(.overline, color: t.rarity.color)
            if !t.owned {
                Text(t.unlockLine).mbText(.caption, color: MB.inkFaint)
                if let price = t.price {
                    Button("Buy · \(price) gold") { if let r = SeasonRewards.item(t.id) { tryOn = TryOnRequest(r, rarity: t.rarity) } }
                        .buttonStyle(MBSecondaryButtonStyle(size: .small))
                        .accessibilityIdentifier("skin-buy-" + t.id)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(MB.Space.s)
        .mbCard(lift: .flat)
    }

    private func equip(_ t: SkinTile) {
        guard t.owned else { return }
        MBHaptics.play(.select)
        MBSound.play(.tap)
        season.equip(t.id, replacing: true)
        previewID = nil
        flash = true
        Task {
            try? await Task.sleep(nanoseconds: 400_000_000)
            flash = false
        }
    }
}
