import SwiftUI
import Simulation

struct LookEditor<Preview: View, Tabs: View, Choices: View>: View {
    var item: WardrobeItem?
    var changed: Bool = false
    var canTakeOff: Bool = false
    var onUse: () -> Void = {}
    var onBuy: () -> Void = {}
    var onTakeOff: () -> Void = {}
    @ViewBuilder var preview: Preview
    @ViewBuilder var tabs: Tabs
    @ViewBuilder var choices: Choices

    var body: some View {
        MBScroll(lazy: false) {
            preview.frame(maxWidth: .infinity)
            if let item { name(item) }
            tabs
            choices
            if let item { action(item) }
        }
    }

    private func name(_ item: WardrobeItem) -> some View {
        VStack(spacing: MB.Space.xxs) {
            Text(item.title).mbText(.pageTitle, color: MB.ink).multilineTextAlignment(.center)
            Text(line(item)).mbText(.body, color: MB.inkSoft).multilineTextAlignment(.center)
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }

    private func line(_ item: WardrobeItem) -> String {
        if item.worn && !changed { return "In use" }
        if item.owned { return "Yours" }
        if let price = item.price { return "Costs " + StoreText.gold(price) }
        return item.how
    }

    @ViewBuilder private func action(_ item: WardrobeItem) -> some View {
        if item.owned && (!item.worn || changed) {
            Button { onUse() } label: { Text("Use it").frame(maxWidth: .infinity) }
                .buttonStyle(MBPrimaryButtonStyle(size: .large))
                .accessibilityIdentifier("wardrobe-use")
        } else if item.owned {
            if canTakeOff {
                Button { onTakeOff() } label: { Text("Take off").frame(maxWidth: .infinity) }
                    .buttonStyle(MBSecondaryButtonStyle(size: .large))
                    .accessibilityIdentifier("wardrobe-take-off")
            }
        } else if let price = item.price {
            Button { onBuy() } label: { Text("Buy \u{00B7} " + StoreText.gold(price)).frame(maxWidth: .infinity) }
                .buttonStyle(MBPrimaryButtonStyle(size: .large))
                .accessibilityIdentifier("wardrobe-buy")
        }
    }
}

struct LookChoiceRow: View {
    var items: [WardrobeItem]
    var pickedID: String?
    var onPick: (WardrobeItem) -> Void

    var body: some View {
        ScrollViewReader { (proxy: ScrollViewProxy) in
            ScrollView(.horizontal) {
                HStack(alignment: .top, spacing: MB.Space.s) {
                    ForEach(items) { (item: WardrobeItem) in tile(item).id(item.id) }
                }
                .padding(.horizontal, MB.Space.page)
                .padding(.vertical, MB.Space.xxs)
            }
            .scrollIndicators(.hidden)
            .padding(.horizontal, -MB.Space.page)
            .onAppear { if let pickedID { proxy.scrollTo(pickedID, anchor: .center) } }
        }
    }

    private func width(_ item: WardrobeItem) -> CGFloat {
        if case .skin(let s) = item.art, s.kind == .bankCard { return 140 }
        return 96
    }

    private func tile(_ item: WardrobeItem) -> some View {
        let locked: Bool = !item.owned
        let picked: Bool = pickedID == item.id
        let shape = RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous)
        return Button {
            MBHaptics.play(.tick)
            onPick(item)
        } label: {
            VStack(spacing: MB.Space.xs) {
                art(item)
                    .frame(width: width(item), height: 88)
                    .background(shape.fill(MB.well))
                    .clipShape(shape)
                    .overlay(alignment: .bottomTrailing) {
                        if locked { MBIconView(.lock, size: 14, color: MB.ink).padding(MB.Space.xs) }
                    }
                    .overlay(shape.strokeBorder(picked ? MB.brassHi : Color.clear, lineWidth: 3))
                Text(item.title).mbText(.caption, color: MB.ink).lineLimit(2).multilineTextAlignment(.center)
                Text(state(item)).mbText(.micro, color: item.worn ? MB.gain : MB.inkSoft).lineLimit(1).minimumScaleFactor(0.7)
            }
            .frame(width: width(item))
            .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(picked ? [.isButton, .isSelected] : .isButton)
        .accessibilityLabel(item.title + (item.worn ? ", in use" : (locked ? ", locked. " + item.how : "")))
        .accessibilityIdentifier("wardrobe-item-" + item.id)
    }

    @ViewBuilder private func art(_ item: WardrobeItem) -> some View {
        if case .skin(let s) = item.art, s.kind == .bankCard {
            BankCardFace(cardID: s.id, balance: "", digits: "", width: 130)
        } else {
            WardrobeItemArt(item: item)
        }
    }

    private func state(_ item: WardrobeItem) -> String {
        if item.worn { return "In use" }
        if item.owned { return "Yours" }
        if let price = item.price { return StoreText.gold(price) }
        return "See how"
    }
}

enum WardrobeOrder {
    static func rank(owned: Bool, price: Int?, source: WardrobeSource, how: String) -> Int {
        if owned { return 0 }
        if price != nil { return 1 }
        if level(how) != nil || source == .pass { return 2 }
        return source == .boxes ? 3 : 4
    }

    static func level(_ how: String) -> Int? {
        let words: [Substring] = how.split(separator: " ")
        guard let i = words.firstIndex(where: { (w: Substring) -> Bool in w.lowercased() == "level" }), i + 1 < words.count else { return nil }
        return Int(words[i + 1].prefix { (c: Character) -> Bool in c.isNumber })
    }

    static func sorted(_ items: [WardrobeItem]) -> [WardrobeItem] {
        items.sorted { (a: WardrobeItem, b: WardrobeItem) -> Bool in
            let ra: Int = rank(owned: a.owned, price: a.price, source: a.source, how: a.how)
            let rb: Int = rank(owned: b.owned, price: b.price, source: b.source, how: b.how)
            if ra != rb { return ra < rb }
            if a.theme != b.theme { return a.theme < b.theme }
            let la: Int = level(a.how) ?? 0
            let lb: Int = level(b.how) ?? 0
            return la == lb ? a.title < b.title : la < lb
        }
    }
}

struct WardrobeItemArt: View {
    var item: WardrobeItem

    var body: some View {
        switch item.art {
        case .outfit(let id):
            if let r = LookKit.item(id) { RewardPicture(item: Unlockable(r), size: 60) } else { Color.clear }
        case .head(let l): AvatarHead(look: l, size: 56)
        case .backdrop(let r): BackdropFill(reward: r, scrim: 0.2)
        case .card(let d): CardThumb(def: d, width: 80)
        case .flair(let r): FlairMark(reward: r, size: 48)
        case .swatch(let hex): Circle().fill(MB.swatch(UInt32(truncatingIfNeeded: hex))).frame(width: 46, height: 46)
        case .skin(let s): skin(s)
        case .emblem(let spec): EmblemView(spec: spec, size: 52)
        case .logo(let id): LogoBadge(logoID: id, size: 52)
        }
    }

    @ViewBuilder private func skin(_ s: MBSkinItem) -> some View {
        if let r = SeasonRewards.item(s.id) {
            CosmeticScene(reward: r, rarity: item.rarity ?? .common)
        } else if let art = s.art {
            MBArt(art)
        } else {
            Rectangle().fill(MB.ground)
        }
    }
}
