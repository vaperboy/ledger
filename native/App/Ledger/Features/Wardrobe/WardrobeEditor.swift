import SwiftUI
import Simulation

extension View {
    func editorTabSize() -> some View { dynamicTypeSize(...LookEditorMetrics.tabTextCap) }
}

enum LookEditorMetrics {
    static let tabTextCap: DynamicTypeSize = .xxxLarge

    static func previewHeight(room: CGFloat) -> CGFloat { min(232, max(104, room * 0.4)) }

    static let roomForFixedRows: CGFloat = 340

    static func scrollsEverything(room: CGFloat, largeText: Bool) -> Bool { largeText || room < roomForFixedRows }

    static func previewScale(natural: CGFloat, height: CGFloat) -> CGFloat { natural > height && natural > 0 ? height / natural : 1 }
}

struct LookFit<Content: View>: View {
    var height: CGFloat
    @ViewBuilder var content: Content
    @State private var natural: CGFloat = 0

    var body: some View {
        content
            .fixedSize()
            .onGeometryChange(for: CGFloat.self) { (g: GeometryProxy) -> CGFloat in g.size.height } action: { (h: CGFloat) in natural = h }
            .scaleEffect(LookEditorMetrics.previewScale(natural: natural, height: height))
            .frame(height: height)
    }
}

struct LookEditor<Preview: View, Tabs: View, Choices: View>: View {
    var item: WardrobeItem?
    var heading: String = ""
    var note: String = ""
    var changed: Bool = false
    var canTakeOff: Bool = false
    var trying: Bool = false
    var onUse: () -> Void = {}
    var onBuy: () -> Void = {}
    var onTakeOff: () -> Void = {}
    var onStopTrying: () -> Void = {}
    @ViewBuilder var preview: Preview
    @ViewBuilder var tabs: Tabs
    @ViewBuilder var choices: Choices

    @Environment(\.dynamicTypeSize) private var type
    @ScaledMetric(relativeTo: .body) private var barHeight: CGFloat = 46

    var body: some View {
        GeometryReader { (g: GeometryProxy) in
            layout(room: g.size.height)
                .frame(maxWidth: 560)
                .frame(maxWidth: .infinity)
        }
        .clipped()
        .ignoresSafeArea(.keyboard, edges: .bottom)
    }

    @ViewBuilder private func layout(room: CGFloat) -> some View {
        if LookEditorMetrics.scrollsEverything(room: room, largeText: type.isAccessibilitySize) {
            largeText
        } else {
            regular(room: room)
        }
    }

    private var largeText: some View {
        VStack(spacing: MB.Space.xs) {
            pinnedTabs
            MBScroll(lazy: false) {
                preview.frame(maxWidth: .infinity)
                nameBar
                choices
            }
            .clipped()
        }
    }

    private func regular(room: CGFloat) -> some View {
        VStack(spacing: MB.Space.xs) {
            LookFit(height: LookEditorMetrics.previewHeight(room: room)) { preview }
                .frame(maxWidth: .infinity)
                .padding(.top, MB.Space.xs)
            nameBar
                .frame(height: barHeight)
                .padding(.horizontal, MB.Space.page)
            pinnedTabs
            MBScroll(lazy: false) { choices }
        }
    }

    private var pinnedTabs: some View {
        tabs
            .editorTabSize()
            .padding(.horizontal, MB.Space.page)
    }

    private var nameBar: some View {
        let large: Bool = type.isAccessibilitySize
        let layout: AnyLayout = large ? AnyLayout(VStackLayout(alignment: .leading, spacing: MB.Space.s)) : AnyLayout(HStackLayout(spacing: MB.Space.s))
        return layout {
            VStack(alignment: .leading, spacing: 0) {
                Text(item?.title ?? heading).mbText(.momentTitle, color: MB.ink).lineLimit(1).minimumScaleFactor(0.7)
                if !subline.isEmpty {
                    Text(subline).mbText(.caption, color: note.isEmpty ? MB.inkSoft : MB.brass).lineLimit(2).minimumScaleFactor(0.9)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            if trying {
                Button("Stop trying") { MBHaptics.play(.tick); onStopTrying() }
                    .buttonStyle(MBQuietButtonStyle(textOnly: true))
                    .accessibilityIdentifier("customise-stop-trying")
            }
            if let item { action(item) }
        }
    }

    private var subline: String {
        if !note.isEmpty { return note }
        guard let item else { return "" }
        if item.worn && !changed { return "In use" }
        if item.owned { return "Yours" }
        if let price = item.price { return "Costs " + StoreText.gold(price) }
        return item.how
    }

    @ViewBuilder private func action(_ item: WardrobeItem) -> some View {
        if item.owned && (!item.worn || changed) {
            Button("Use it") { onUse() }
                .buttonStyle(MBPrimaryButtonStyle(size: .large))
                .mbFixedUnlessLarge()
                .accessibilityIdentifier("wardrobe-use")
        } else if item.owned {
            if canTakeOff {
                Button("Take off") { onTakeOff() }
                    .buttonStyle(MBSecondaryButtonStyle(size: .large))
                    .fixedSize()
                    .accessibilityIdentifier("wardrobe-take-off")
            }
        } else if let price = item.price {
            Button("Buy \u{00B7} " + StoreText.gold(price)) { onBuy() }
                .buttonStyle(MBPrimaryButtonStyle(size: .large))
                .fixedSize()
                .accessibilityIdentifier("wardrobe-buy")
        }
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

    static func stateText(_ item: WardrobeItem, allOwned: Bool) -> String {
        if item.worn { return "In use" }
        if item.owned { return allOwned ? "" : "Yours" }
        if let price = item.price { return StoreText.gold(price) }
        return "See how"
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
            }
        } else {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: cards ? 132 : 76), spacing: MB.Space.s, alignment: .top)], spacing: MB.Space.s) {
                ForEach(items) { (item: WardrobeItem) in tile(item) }
            }
        }
    }

    private func tile(_ item: WardrobeItem) -> some View {
        let locked: Bool = !item.owned
        let picked: Bool = pickedID == item.id
        let ringed: Bool = tileWidth == nil ? picked : Self.ringedID(items, pickedID: pickedID) == item.id
        let state: String = Self.stateText(item, allOwned: items.allSatisfy { (i: WardrobeItem) -> Bool in i.owned })
        let shape = RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous)
        return Button {
            MBHaptics.play(.tick)
            onPick(item)
        } label: {
            VStack(spacing: MB.Space.xxs) {
                art(item)
                    .frame(maxWidth: .infinity)
                    .frame(height: cards || tileWidth != nil ? 84 : 68)
                    .background(shape.fill(MBInk(MB.well)))
                    .clipShape(shape)
                    .overlay(alignment: .bottomTrailing) {
                        if locked { MBIconView(.lock, size: 14, color: MB.ink).padding(MB.Space.xs) }
                    }
                    .overlay(alignment: .bottomLeading) {
                        if let background = backgroundID(item) { LookDots(backgroundID: background).padding(MB.Space.xs) }
                    }
                    .overlay(shape.strokeBorder(ringed ? MB.brassHi : Color.clear, lineWidth: 3))
                Text(item.title).mbText(.caption, color: MB.ink).lineLimit(2).multilineTextAlignment(.center)
                if !state.isEmpty {
                    Text(state).mbText(.micro, color: item.worn ? MB.gain : MB.inkSoft).lineLimit(1).minimumScaleFactor(0.9)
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
        case .emblem(let spec): EmblemView(spec: spec, size: 52)
        case .logo(let id): LogoBadge(logoID: id, size: 52)
        case .painting(let banner, let trade, let hue): LookPaintingArt(banner: banner, trade: trade, hue: hue)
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

struct LookPaintingArt: View {
    var banner: String
    var trade: String
    var hue: String?

    var body: some View {
        if let hue {
            let p: CompanyPalette = CompanyPalette.of(hue: hue, tradeID: trade)
            ZStack {
                MB.swatch(p.bottom)
                CompanyBackdrop(backdropID: banner, tradeID: trade)
                LinearGradient(stops: [.init(color: MB.swatch(p.bottom), location: 0.14), .init(color: MB.swatch(p.top).opacity(0.69), location: 0.52),
                                       .init(color: MB.swatch(p.top).opacity(0), location: 0.9)], startPoint: .leading, endPoint: .trailing)
            }
        } else {
            CompanyBackdrop(backdropID: banner, tradeID: trade)
        }
    }
}
