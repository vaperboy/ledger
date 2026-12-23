import SwiftUI
import Simulation

struct WardrobeItemArt: View {
    var item: WardrobeItem

    var body: some View {
        switch item.art {
        case .outfit(let id):
            if let r = LookKit.item(id) { RewardPicture(item: Unlockable(r), size: 60) } else { Color.clear }
        case .head(let l): AvatarHead(look: l, size: 52)
        case .backdrop(let r): BackdropFill(reward: r, scrim: 0.2).frame(width: 72, height: 56).clipShape(RoundedRectangle(cornerRadius: MB.Radius.thumb, style: .continuous))
        case .card(let d): CardThumb(def: d, width: 64)
        case .flair(let r): FlairMark(reward: r, size: 48)
        case .swatch(let hex): Circle().fill(MB.swatch(UInt32(truncatingIfNeeded: hex))).frame(width: 40, height: 40)
        case .skin(let s): skin(s)
        case .emblem(let spec): EmblemView(spec: spec, size: 48)
        case .logo(let id): LogoBadge(logoID: id, size: 48)
        }
    }

    @ViewBuilder private func skin(_ s: MBSkinItem) -> some View {
        let wide: Bool = s.kind == .bankCard
        ZStack {
            if let r = SeasonRewards.item(s.id) { CosmeticScene(reward: r, rarity: item.rarity ?? .common) }
            else if let art = s.art { MBArt(art) }
            else { Rectangle().fill(MBInk(MB.ground)) }
        }
        .frame(width: wide ? 80 : 40, height: wide ? 50 : 60)
        .clipShape(RoundedRectangle(cornerRadius: MB.Radius.thumb, style: .continuous))
    }
}

struct WardrobeGrid: View {
    var items: [WardrobeItem]
    var pickedID: String?
    var onPick: (WardrobeItem) -> Void

    private let columns: [GridItem] = [GridItem(.adaptive(minimum: 96), spacing: MB.Space.s, alignment: .top)]

    var body: some View {
        LazyVGrid(columns: columns, spacing: MB.Space.s) {
            ForEach(items) { (item: WardrobeItem) in tile(item) }
        }
    }

    private func tile(_ item: WardrobeItem) -> some View {
        let locked: Bool = !item.owned
        let picked: Bool = pickedID == item.id
        let shape = RoundedRectangle(cornerRadius: MB.Radius.well, style: .continuous)
        return Button { MBHaptics.play(.tick); onPick(item) } label: {
            VStack(spacing: MB.Space.xs) {
                WardrobeItemArt(item: item)
                    .frame(maxWidth: .infinity, minHeight: 60)
                    .saturation(locked ? 0 : 1)
                    .opacity(locked ? 0.5 : 1)
                    .overlay(alignment: .bottomTrailing) {
                        if locked { MBIconView(.lock, size: 14, color: MB.inkSoft).padding(MB.Space.xs) }
                    }
                Text(item.title).mbText(.caption, color: locked ? MB.inkSoft : MB.ink).lineLimit(2).multilineTextAlignment(.center)
                if item.worn { Text("In use").mbText(.micro, color: MB.gain) }
                else if let price = item.price { Text(StoreText.gold(price)).mbText(.micro, color: MB.brass) }
            }
            .padding(.vertical, MB.Space.xs - MB.Space.l)
            .padding(.horizontal, MB.Space.xs - MB.Space.l)
            .frame(maxWidth: .infinity)
            .mbCard(radius: MB.Radius.well, lift: .flat)
            .mbRarityFrame(picked || item.worn ? nil : item.rarity, radius: MB.Radius.well)
            .overlay(shape.strokeBorder(MBInk(picked ? MB.brassHi : (item.worn ? MB.gain : Color.clear)), lineWidth: 1.5))
            .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
        .accessibilityLabel(item.title + (item.worn ? ", in use" : (locked ? ", locked. " + item.how : "")))
        .accessibilityAddTraits(picked ? .isSelected : [])
        .accessibilityIdentifier("wardrobe-item-" + item.id)
    }
}

struct WardrobeActionRow: View {
    var item: WardrobeItem?
    var changed: Bool = false
    var canTakeOff: Bool = false
    var onUse: () -> Void
    var onBuy: () -> Void
    var onTakeOff: () -> Void

    var body: some View {
        if let item {
            HStack(spacing: MB.Space.m) {
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(item.title).mbText(.name, color: MB.ink).lineLimit(1)
                    Text(line(item)).mbText(.caption, color: MB.inkSoft).lineLimit(2).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: MB.Space.s)
                action(item)
            }
            .frame(minHeight: MB.Space.touch)
        }
    }

    private func line(_ item: WardrobeItem) -> String {
        if item.worn && !changed { return "In use" }
        if item.owned { return "Yours" }
        if let price = item.price { return "Costs " + StoreText.gold(price) }
        return item.how
    }

    @ViewBuilder private func action(_ item: WardrobeItem) -> some View {
        if item.owned && (!item.worn || changed) {
            Button("Use") { onUse() }
                .buttonStyle(MBPrimaryButtonStyle(size: .small))
                .accessibilityIdentifier("wardrobe-use")
        } else if item.owned {
            if canTakeOff { Button("Take off") { onTakeOff() }.buttonStyle(MBQuietButtonStyle(textOnly: true)).accessibilityIdentifier("wardrobe-take-off") }
        } else if let price = item.price {
            Button("Buy \u{00B7} " + StoreText.gold(price)) { onBuy() }
                .buttonStyle(MBPrimaryButtonStyle(size: .small))
                .accessibilityIdentifier("wardrobe-buy")
        }
    }
}

struct WardrobePane<Top: View, Rest: View>: View {
    @ViewBuilder var top: Top
    @ViewBuilder var rest: Rest

    var body: some View {
        VStack(spacing: 0) {
            top
                .padding(.horizontal, MB.Space.page)
                .padding(.top, MB.Space.m)
                .padding(.bottom, MB.Space.s)
                .frame(maxWidth: 560)
                .frame(maxWidth: .infinity)
            MBScroll { rest }
        }
    }
}
