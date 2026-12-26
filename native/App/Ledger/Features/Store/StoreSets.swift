import SwiftUI
import Countries
import Simulation

private struct StorePriceChip: View {
    var price: Int

    var body: some View {
        StoreCoinLabel(amount: price)
            .storeText(.button, MBStoreTone.goldInk)
            .fixedSize()
            .padding(.horizontal, MB.Space.l)
            .frame(minHeight: 38)
            .background(Capsule().fill(LinearGradient(colors: [MBStoreTone.goldHi, MBStoreTone.goldLo], startPoint: .top, endPoint: .bottom)))
    }
}

struct StoreSetPicture: View {
    var items: [GoldCosmetic]
    @ObservedObject private var local = ProfileLocal.shared

    static let height: CGFloat = 164

    var body: some View {
        GeometryReader { (g: GeometryProxy) in
            row(g.size)
                .frame(width: g.size.width, height: g.size.height, alignment: .bottom)
                .clipped()
        }
        .frame(height: Self.height)
        .accessibilityHidden(true)
    }

    private var mixed: Bool { Set(items.map { (c: GoldCosmetic) -> String in c.item.kind.rawValue }).count > 1 }

    @ViewBuilder private func row(_ size: CGSize) -> some View {
        if mixed {
            pieces(size)
        } else {
            alike(size)
        }
    }

    private func pieces(_ size: CGSize) -> some View {
        let part: CGFloat = size.width / CGFloat(max(1, items.count))
        return HStack(spacing: 0) {
            ForEach(items) { (c: GoldCosmetic) in
                Group {
                    if c.item.kind == .richListFlair {
                        FlairMark(reward: c.item, size: min(part * 0.82, 76))
                    } else {
                        StorePrizeArt(reward: c.item, width: max(1, part - MB.Space.xxs),
                                      height: c.item.kind == .bankCard ? max(1, part - MB.Space.xxs) * 0.63 : size.height * 0.82)
                    }
                }
                .frame(width: part, height: size.height)
            }
        }
    }

    @ViewBuilder private func alike(_ size: CGSize) -> some View {
        let shown: [GoldCosmetic] = Array(items.prefix(4))
        let part: CGFloat = size.width / CGFloat(max(1, shown.count))
        switch shown.first?.item.kind {
        case .outfit, .hair, .face, .skin:
            let width: CGFloat = min(part * 1.45, size.height / AvatarArt.aspect)
            ZStack(alignment: .bottom) {
                ForEach(Array(shown.enumerated()), id: \.element.id) { (i: Int, c: GoldCosmetic) in
                    HalfBodyAvatar(look: Wearing.look(local.avatar, wearing: c.item) ?? local.avatar, width: width)
                        .offset(x: (CGFloat(i) - CGFloat(shown.count - 1) / 2) * part)
                }
            }
        case .backdrop, .screenBackground:
            HStack(spacing: MB.Space.xxs) {
                ForEach(shown) { (c: GoldCosmetic) in
                    StorePrizeArt(reward: c.item, width: max(1, part - MB.Space.xxs), height: size.height)
                }
            }
        default:
            HStack(spacing: 0) {
                ForEach(shown) { (c: GoldCosmetic) in
                    FlairMark(reward: c.item, size: min(part * 0.82, 76))
                        .frame(width: part, height: size.height)
                }
            }
        }
    }
}

private struct StoreSetCard: View {
    var set: ItemBundle
    var fact: String
    var action: () -> Void

    private var height: CGFloat { self.set.isMatching ? StoreSetStage.height : StoreSetPicture.height }

    var body: some View {
        Button { MBHaptics.play(.tick); action() } label: {
            VStack(spacing: 0) {
                ZStack {
                    RadialGradient(colors: [MBRarity(set.items.first?.rarity ?? .rare).vivid.opacity(0.55), MBStoreTone.shelf],
                                   center: .center, startRadius: 0, endRadius: 220)
                    MBStoreRays(color: MBStoreTone.ink, size: 380, strength: 0.1)
                    if set.isMatching {
                        StoreSetStage(items: set.items)
                    } else {
                        StoreSetPicture(items: set.items)
                    }
                }
                .frame(height: height)
                .clipped()
                .mbSheen(cornerRadius: .zero)
                StoreCardFooter(name: set.title, fact: fact, saving: set.singlesPrice - set.price, places: StorePlayer.places(set.items), price: set.price)
            }
            .storeTile(edge: MBStoreTone.ink.opacity(0.18))
        }
        .buttonStyle(MBPressStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel([set.title, fact, "You save " + StoreText.gold(set.singlesPrice - set.price), StoreText.gold(set.price)].joined(separator: ", "))
        .accessibilityAddTraits(.isButton)
    }
}

private struct StoreCardFooter: View {
    var name: String
    var fact: String
    var saving: Int
    var places: String
    var price: Int

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: MB.Space.s) {
                words.frame(idealWidth: 150, maxWidth: .infinity, alignment: .leading)
                StorePriceChip(price: price)
            }
            VStack(alignment: .leading, spacing: MB.Space.s) {
                words
                StorePriceChip(price: price)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(MB.Space.m)
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: MB.Space.xxs) {
            Text(name).storeText(.button)
            Text(fact).storeText(.note, MBStoreTone.soft)
            StoreSaveMark(amount: saving)
            if !places.isEmpty { Text(places).storeText(.note, MBStoreTone.faint) }
        }
        .multilineTextAlignment(.leading)
        .fixedSize(horizontal: false, vertical: true)
    }
}

struct StoreBoxStack: View {
    var kinds: [BoxKind]
    var size: CGFloat

    var body: some View {
        let shown: [BoxKind] = Array(kinds.prefix(4))
        GeometryReader { (g: GeometryProxy) in
            let box: CGFloat = min(size, g.size.width * 0.55)
            let step: CGFloat = shown.count > 1 ? min(box * 0.62, (g.size.width - box * 1.1) / CGFloat(shown.count - 1)) : 0
            ZStack {
                ForEach(Array(shown.enumerated()), id: \.offset) { (i: Int, kind: BoxKind) in
                    BoxPicture(kind: kind, size: box)
                        .mbDrop(0.5, radius: 8, y: 6)
                        .offset(x: (CGFloat(i) - CGFloat(shown.count - 1) / 2) * step, y: i % 2 == 0 ? MB.Space.xs : -MB.Space.xs)
                }
            }
            .frame(width: g.size.width, height: g.size.height)
        }
        .accessibilityHidden(true)
    }
}

private struct StoreBoxOffer: View {
    var name: String
    var fact: String
    var counter: String = ""
    var odds: [String]
    var kinds: [BoxKind]
    var picture: CGFloat
    var price: Int
    var back: String? = nil
    var saving: Int = 0
    var art: String? = nil
    var action: () -> Void
    @Environment(GameStore.self) private var store

    var body: some View {
        Button(action: tap) {
            VStack(spacing: MB.Space.xs) {
                hero
                Text(name).storeText(.button)
                Text(fact).storeText(.note, MBStoreTone.soft)
                ForEach(odds, id: \.self) { (line: String) in Text(line).storeText(.note, MBStoreTone.faint) }
                if let back { Text(back).storeText(.note, MBStoreTone.urgent) }
                if back == nil && !counter.isEmpty { Text(counter).storeText(.note, MBStoreTone.faint) }
                StoreSaveMark(amount: saving)
                Spacer(minLength: 0)
                StorePriceChip(price: price)
            }
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .padding(MB.Space.m)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .storeTile(fill: MBStoreTone.boxRay.opacity(0.14), edge: MBStoreTone.boxRay.opacity(0.4))
            .saturation(back == nil ? 1 : 0.3)
        }
        .buttonStyle(MBPressStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(([name, fact, saving > 0 ? "You save " + StoreText.gold(saving) : "", back.map { "Sold out, " + $0 } ?? counter, StoreText.gold(price)] + odds).filter { !$0.isEmpty }.joined(separator: ", "))
        .accessibilityAddTraits(.isButton)
    }

    @ViewBuilder private var hero: some View {
        if let art, StoreArt.source(art) != nil {
            Color.clear
                .frame(height: picture * 1.2)
                .overlay { MBArt(.file(art), contentMode: .fill) }
                .clipShape(RoundedRectangle(cornerRadius: MBStoreTone.tileRadius, style: .continuous))
                .mbSheen(cornerRadius: MBStoreTone.tileRadius)
                .accessibilityHidden(true)
        } else {
            StoreBoxStack(kinds: kinds, size: picture)
                .frame(height: picture * 1.2)
                .background { RadialGradient(colors: [kinds.last?.drawingColors.first?.opacity(0.7) ?? MBStoreTone.boxRay.opacity(0.6), .clear], center: .center, startRadius: 0, endRadius: picture) }
        }
    }

    private func tap() {
        if let back {
            MBHaptics.play(.refuse)
            store.tell("", "Sold out. " + back + ".", tone: "warn")
        } else {
            MBHaptics.play(.tick)
            action()
        }
    }
}

struct StoreBundleShelf: View {
    var title: String = "Bundles"
    var starter: StarterPack?
    var sets: [ItemBundle]
    var bundles: [BundleSummary]
    var ask: (GoldGood) -> Void
    var open: ((StorePageOffer) -> Void)? = nil

    private func pick(_ offer: StorePageOffer) {
        if let open { open(offer) } else { ask(offer.good) }
    }

    var body: some View {
        if starter != nil || !sets.isEmpty || !bundles.isEmpty {
            VStack(alignment: .leading, spacing: MB.Space.s) {
                StoreShelfTitle(title: title)
                if let starter { starterCard(starter) }
                ForEach(sets) { (b: ItemBundle) in setCard(b) }
                if !bundles.isEmpty {
                    StoreTileGrid(columns: StoreGrid.columns(count: bundles.count, most: 2)) {
                        ForEach(bundles) { (b: BundleSummary) in boxCard(b) }
                    }
                }
            }
        }
    }

    private func off(_ percent: Int, was: Int) -> String {
        Figures.percentPoints(Double(percent), decimals: 0) + " less than buying one by one (" + was.whole + ")"
    }

    private func starterCard(_ s: StarterPack) -> some View {
        let kinds: [BoxKind] = s.boxes.flatMap { (b: (kind: BoxKind, count: Int)) -> [BoxKind] in Array(repeating: b.kind, count: b.count) }
        let odds: [String] = s.boxes.map { (b: (kind: BoxKind, count: Int)) -> String in b.kind.title + ": " + StoreOdds.line(b.kind) }
        return StoreBoxOffer(name: "Starter pack", fact: StorePurchase.boxText(s) + ". " + off(s.percent, was: s.singlesPrice) + ". One per player.",
                             odds: odds, kinds: kinds, picture: 116, price: s.price, saving: s.singlesPrice - s.price, action: { pick(.starter(s)) })
            .mbSheen(cornerRadius: MBStoreTone.radius)
            .accessibilityIdentifier("store-starter")
    }

    private func setCard(_ b: ItemBundle) -> some View {
        let count: String = b.items.count == b.full ? "\(b.items.count) items" : "\(b.items.count) items you do not have"
        return StoreSetCard(set: b, fact: count + ". " + off(b.percent, was: b.singlesPrice), action: { pick(.itemSet(b)) })
            .accessibilityIdentifier("store-set-" + b.id)
    }

    private func boxCard(_ s: BundleSummary) -> some View {
        let b: BoxBundle = s.bundle
        return StoreBoxOffer(name: s.title, fact: s.fact + " than single boxes", counter: s.counter, odds: [StoreOdds.line(b.kind)],
                             kinds: Array(repeating: b.kind, count: min(3, b.count)), picture: 76, price: b.price, back: s.back, saving: b.singlesPrice - b.price, art: "offer.boxbundle." + b.id, action: { pick(.bundle(s)) })
            .accessibilityIdentifier("store-bundle-" + b.id)
    }
}

struct StoreCollectionShelves: View {
    var owned: Set<String>
    var open: (String) -> Void

    var body: some View {
        let pool: [GoldCosmetic] = StoreRotation.eligible().filter { (c: GoldCosmetic) -> Bool in CharacterLibrary.isDrawn(c.id) }
        VStack(alignment: .leading, spacing: MB.Space.l) {
            ForEach(StoreCollection.allCases, id: \.self) { (collection: StoreCollection) in
                shelf(collection, StoreCollection.items(kind: collection.kind, pool: pool, owned: owned))
            }
        }
    }

    @ViewBuilder private func shelf(_ collection: StoreCollection, _ items: [GoldCosmetic]) -> some View {
        let prices = StorePrices()
        if !items.isEmpty {
            VStack(alignment: .leading, spacing: MB.Space.s) {
                StoreShelfTitle(title: collection.title, line: collection == .building ? "Roofs for your company buildings, each made for its part of the world." : "")
                StoreTileGrid(columns: StoreGrid.columns(count: items.count, most: 3)) {
                    ForEach(items) { (c: GoldCosmetic) in
                        StoreItemTile(reward: c.item, rarity: MBRarity(c.rarity), price: prices.price(c.id) ?? 0, caption: collection == .building ? c.item.detail : "") { open(c.id) }
                            .accessibilityIdentifier("store-collection-" + c.id)
                    }
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("store-shelf-" + collection.rawValue)
        }
    }
}
