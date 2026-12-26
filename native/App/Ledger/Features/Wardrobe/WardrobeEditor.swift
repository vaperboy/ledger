import SwiftUI
import Simulation

extension View {
    func editorTabSize() -> some View { dynamicTypeSize(...LookEditorMetrics.tabTextCap) }
}

enum LookEditorMetrics {
    static let tabTextCap: DynamicTypeSize = .xxxLarge
}

struct LookTick: View {
    var body: some View {
        ZStack {
            Circle().fill(MB.ink)
            MBIconView(.check, size: 12, color: MB.ground)
        }
        .frame(width: 20, height: 20)
        .accessibilityHidden(true)
    }
}

struct LookChoiceRow: View {
    var items: [WardrobeItem]
    var pickedID: String?
    var tileWidth: CGFloat? = nil
    var onPick: (WardrobeItem) -> Void

    static func ringedID(_ items: [WardrobeItem], pickedID: String?) -> String? {
        pickedID ?? items.first { (item: WardrobeItem) -> Bool in item.worn }?.id
    }

    static func priceText(_ item: WardrobeItem) -> String {
        guard !item.owned, let price = item.price else { return "" }
        return StoreText.gold(price)
    }

    static func artHeight(_ item: WardrobeItem, tileWidth: CGFloat?) -> CGFloat {
        guard let tileWidth else { return 68 }
        if case .outfit = item.art { return (tileWidth * AvatarArt.aspect).rounded(.up) + MB.Space.xs }
        return 84
    }

    private var cards: Bool {
        items.contains { (item: WardrobeItem) -> Bool in
            if case .skin(let s) = item.art { return s.kind == .bankCard }
            return false
        }
    }

    var body: some View {
        if let tileWidth {
            ScrollViewReader { (proxy: ScrollViewProxy) in
                ScrollView(.horizontal) {
                    LazyHStack(alignment: .top, spacing: MB.Space.s) {
                        ForEach(items) { (item: WardrobeItem) in tile(item).frame(width: tileWidth) }
                    }
                    .padding(.vertical, MB.Space.xxs)
                }
                .scrollIndicators(.hidden)
                .contentMargins(.horizontal, MB.Space.page, for: .scrollContent)
                .padding(.horizontal, -MB.Space.page)
                .onAppear {
                    if let id = Self.ringedID(items, pickedID: pickedID) { proxy.scrollTo(id, anchor: .center) }
                }
                .onChange(of: items.map(\.id)) { (_: [String], now: [String]) in
                    if let id = Self.ringedID(items, pickedID: pickedID), now.contains(id) { proxy.scrollTo(id, anchor: .center) }
                }
            }
        } else {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: cards ? 132 : 76), spacing: MB.Space.s, alignment: .top)], spacing: MB.Space.s) {
                ForEach(items) { (item: WardrobeItem) in tile(item) }
            }
        }
    }

    func tile(_ item: WardrobeItem) -> some View {
        let locked: Bool = !item.owned
        let picked: Bool = pickedID == item.id
        let ringed: Bool = tileWidth == nil ? picked : Self.ringedID(items, pickedID: pickedID) == item.id
        let price: String = Self.priceText(item)
        let shape = RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous)
        return Button {
            MBHaptics.play(.tick)
            onPick(item)
        } label: {
            VStack(spacing: MB.Space.xxs) {
                art(item)
                    .frame(maxWidth: .infinity)
                    .frame(height: cards ? 84 : Self.artHeight(item, tileWidth: tileWidth))
                    .background(shape.fill(MBInk(MB.well)))
                    .clipShape(shape)
                    .overlay(alignment: .bottomTrailing) {
                        if locked { MBIconView(.lock, size: 14, color: MB.ink).padding(MB.Space.xs) }
                    }
                    .overlay(alignment: .bottomLeading) {
                        if let background = backgroundID(item) { LookDots(backgroundID: background).padding(MB.Space.xs) }
                    }
                    .overlay(shape.strokeBorder(ringed ? MB.brassHi : Color.clear, lineWidth: 3))
                    .overlay(alignment: .topTrailing) {
                        if item.worn { LookTick().padding(MB.Space.xxs) }
                    }
                if !price.isEmpty {
                    Text(price).mbText(.micro, color: MB.inkSoft).lineLimit(1).minimumScaleFactor(0.9)
                }
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(picked ? [.isButton, .isSelected] : .isButton)
        .accessibilityLabel(item.title + (item.worn ? ", in use" : (locked ? ", locked. " + item.how : "")))
        .accessibilityIdentifier("wardrobe-item-" + item.id)
    }

    private func backgroundID(_ item: WardrobeItem) -> String? {
        guard case .skin(let s) = item.art, s.kind == .screenBackground else { return nil }
        return s.id
    }

    @ViewBuilder private func art(_ item: WardrobeItem) -> some View {
        if case .skin(let s) = item.art, s.kind == .bankCard {
            BankCardFace(cardID: s.id, balance: "", digits: "", width: 124)
        } else if let tileWidth, case .outfit(let id) = item.art,
                  let look = LookKit.item(id).flatMap({ (r: SeasonReward) -> AvatarLook? in Wearing.look(ProfileLocal.shared.avatar, wearing: r) }) {
            HalfBodyAvatar(look: look, width: tileWidth)
                .frame(height: Self.artHeight(item, tileWidth: tileWidth), alignment: .bottom)
        } else {
            WardrobeItemArt(item: item)
        }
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
        }
    }

    @ViewBuilder private func skin(_ s: MBSkinItem) -> some View {
        if let r = SeasonRewards.item(s.id) {
            CosmeticScene(reward: r, rarity: item.rarity ?? .common)
        } else if let art = s.art {
            MBArt(art)
        } else {
            Rectangle().fill(MBInk(MB.ground))
        }
    }
}
