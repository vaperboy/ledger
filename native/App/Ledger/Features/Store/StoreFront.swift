import SwiftUI
import Simulation
import GameCore

enum StoreFront {
    static func prizes(_ set: EventSet) -> [GoldCosmetic] {
        set.items.compactMap { (id: String) -> GoldCosmetic? in GoldCosmetics.cosmetic(id) }
            .sorted { (a: GoldCosmetic, b: GoldCosmetic) -> Bool in a.rarity.rank != b.rarity.rank ? a.rarity.rank > b.rarity.rank : a.id < b.id }
    }

    static func outfit(_ all: [GoldCosmetic]) -> GoldCosmetic? { lead(all.filter { $0.item.kind == .outfit }) }

    static func hall(_ all: [GoldCosmetic]) -> GoldCosmetic? { lead(all.filter { $0.item.kind == .backdrop }) }

    private static func lead(_ sorted: [GoldCosmetic]) -> GoldCosmetic? {
        guard let best = sorted.first?.rarity else { return nil }
        return sorted.last { $0.rarity == best }
    }

    static func orbs(_ all: [GoldCosmetic], worn: GoldCosmetic?, hall: GoldCosmetic?) -> [GoldCosmetic] {
        let rest: [GoldCosmetic] = all.filter { $0.id != worn?.id && $0.id != hall?.id }
        let marks: [GoldCosmetic] = rest.filter { $0.item.kind == .richListFlair }
        let flairs: [GoldCosmetic] = Array(marks.suffix(1)) + Array(marks.dropLast().prefix(1))
        let ground: [GoldCosmetic] = Array(rest.filter { $0.item.kind == .backdrop || $0.item.kind == .screenBackground }.prefix(1))
        let outfit: [GoldCosmetic] = Array(rest.filter { $0.item.kind == .outfit }.prefix(1))
        let picked: [GoldCosmetic] = flairs + ground + outfit
        let filler: [GoldCosmetic] = rest.filter { (c: GoldCosmetic) -> Bool in !picked.contains { $0.id == c.id } }
        return picked + Array(filler.prefix(max(0, 4 - picked.count)))
    }

    static func eventLine(count: Int, daysLeft: Int) -> String {
        let time: String = daysLeft <= 1 ? "Less than \(RealTimeWords.days(1)) left" : RealTimeWords.daysLeft(daysLeft)
        return "\(count) prizes you can only win here. " + time
    }

    static func snows(_ setID: String) -> Bool { ["winter", "alpine"].contains(setID) }

    @MainActor static func looks(_ items: [MBSkinItem], owned: Set<String>) -> [MBSkinItem] {
        let prices = StorePrices()
        let open: [MBSkinItem] = items.filter { !StoreLooks.isOwned($0.id, owned) }
        let priced: [MBSkinItem] = open.filter { prices.price($0.id) != nil }
            .sorted { (a: MBSkinItem, b: MBSkinItem) -> Bool in
                let first: Int = prices.price(a.id) ?? 0
                let second: Int = prices.price(b.id) ?? 0
                return first != second ? first > second : a.id < b.id
            }
        let won: [MBSkinItem] = open.filter { prices.price($0.id) == nil }
        let mine: [MBSkinItem] = items.filter { StoreLooks.isOwned($0.id, owned) }
        return Array((priced + won + mine).prefix(3))
    }

    static func gold(_ packs: [GoldPack]) -> (lead: GoldPack?, small: [GoldPack]) {
        let sorted: [GoldPack] = packs.sorted { (a: GoldPack, b: GoldPack) -> Bool in a.gold < b.gold }
        return (lead: sorted.dropFirst(3).first, small: Array(sorted.prefix(3)))
    }
}

struct StoreFrontSection<Content: View>: View {
    var label: String
    var identifier: String
    var action: () -> Void
    @ViewBuilder var content: () -> Content

    var body: some View {
        Button { MBHaptics.play(.tick); action() } label: {
            content()
                .frame(maxWidth: .infinity)
                .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier(identifier)
    }
}

struct StoreFrontPill: View {
    var text: String
    var coins: Int?
    var gold = true

    var body: some View {
        Group {
            if let coins { StoreCoinLabel(lead: text, amount: coins) } else { Text(text) }
        }
        .storeText(.name, MBStoreTone.goldInk)
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .padding(.horizontal, MB.Space.l)
        .frame(minHeight: MB.Space.touch)
        .background(Capsule().fill(gold ? MBStoreTone.gold : MBStoreTone.ink))
    }
}

struct StoreFrontCards: View {
    var action: () -> Void
    @Environment(GameStore.self) private var store
    @ObservedObject private var season = SeasonModel.shared

    private static let glowHeight: CGFloat = 404
    private static let fanHeight: CGFloat = 176

    var body: some View {
        let owned: Set<String> = LookKit.ownedLooks(level: AvatarModel.shared.bestLevel)
        let items: [MBSkinItem] = StoreFront.looks(StoreLooks.bankCards, owned: owned)
        if let lead = items.first {
            let mine: Bool = StoreLooks.isOwned(lead.id, owned)
            let price: Int? = StoreLooks.price(lead.id)
            let how: String = mine ? "Yours" : price.map { StoreText.gold($0) } ?? StoreLooks.how(lead.id)
            StoreFrontSection(label: ["Bank cards", lead.title, lead.rarity.title, how].joined(separator: ", "), identifier: "store-door-cards", action: action) {
                VStack(alignment: .leading, spacing: MB.Space.l) {
                    Text("Cards worth showing").storeText(.title)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, MB.Space.page)
                    fan(items)
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: MB.Space.m) { name(lead); Spacer(minLength: MB.Space.s); state(mine: mine, price: price, how: how) }
                        VStack(alignment: .leading, spacing: MB.Space.s) { name(lead); state(mine: mine, price: price, how: how) }
                    }
                    .padding(.horizontal, MB.Space.page)
                }
                .padding(.vertical, MB.Space.l)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(alignment: .top) { glow }
            }
        }
    }

    private var glow: some View {
        Color.clear
            .frame(height: Self.glowHeight)
            .overlay {
                ZStack {
                    LinearGradient(stops: [.init(color: MBStoreTone.navy, location: 0),
                                           .init(color: MBStoreTone.lookTop, location: 0.14),
                                           .init(color: MBStoreTone.navy, location: 1)], startPoint: .top, endPoint: .bottom)
                    MBStoreRays(color: MBStoreTone.lookRay, size: 560, strength: 0.4).offset(y: -52)
                    LinearGradient(stops: [.init(color: MBStoreTone.lookTop.opacity(0.8), location: 0.08),
                                           .init(color: MBStoreTone.lookTop.opacity(0), location: 0.26)], startPoint: .top, endPoint: .bottom)
                }
            }
            .clipped()
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    private func fan(_ items: [MBSkinItem]) -> some View {
        let figures: (balance: String, digits: String) = store.homeCardFigures
        return ZStack {
            if items.count > 1 { side(items[1], angle: -15, x: -98) }
            if items.count > 2 { side(items[2], angle: 15, x: 98) }
            BankCardFace(cardID: items[0].id, balance: figures.balance, digits: figures.digits, width: 240, holder: StorePlayer.name)
                .mbDrop(0.45, radius: 16, y: 10)
        }
        .frame(maxWidth: .infinity)
        .frame(height: Self.fanHeight)
        .clipped()
    }

    private func side(_ item: MBSkinItem, angle: Double, x: CGFloat) -> some View {
        BankCardFace(cardID: item.id, balance: "", digits: "", width: 190)
            .rotationEffect(.degrees(angle))
            .offset(x: x, y: 15)
    }

    private func name(_ item: MBSkinItem) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xxs) {
            Text(item.title).storeText(.button)
            Text(item.rarity.title).storeText(.body, item.rarity.color)
        }
        .multilineTextAlignment(.leading)
        .fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder private func state(mine: Bool, price: Int?, how: String) -> some View {
        if !mine, let price {
            StoreFrontPill(text: "Get it for", coins: price)
        } else {
            Text(how).storeText(.body, mine ? MBStoreTone.soft : MBStoreTone.gold)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

struct StoreFrontBackdrops: View {
    var action: () -> Void
    @ObservedObject private var season = SeasonModel.shared

    static let tall: CGFloat = 1.72
    static let widest: CGFloat = 118
    static let lift: CGFloat = 1.06

    var body: some View {
        let owned: Set<String> = LookKit.ownedLooks(level: AvatarModel.shared.bestLevel)
        let items: [MBSkinItem] = StoreFront.looks(StoreLooks.backgrounds, owned: owned)
        if let lead = items.first {
            let row: [MBSkinItem] = StoreLooks.featuredMiddle(items)
            let spoken: String = row.map { (item: MBSkinItem) -> String in item.title + ", " + note(item, owned) }.joined(separator: ". ")
            StoreFrontSection(label: StoreLooks.backgroundsHeading + ". " + spoken, identifier: "store-door-looks", action: action) {
                VStack(alignment: .leading, spacing: MB.Space.m) {
                    Text(StoreLooks.backgroundsHeading).storeText(.section)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                    frames(row, lead: lead.id)
                    HStack(alignment: .top, spacing: MBStoreTone.gap) {
                        ForEach(row) { (item: MBSkinItem) in words(item, owned) }
                    }
                    .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                }
                .padding(.horizontal, MB.Space.page)
            }
        }
    }

    private func note(_ item: MBSkinItem, _ owned: Set<String>) -> String {
        StoreLooks.isOwned(item.id, owned) ? "Yours" : StoreLooks.price(item.id).map { StoreText.gold($0) } ?? "See how"
    }

    private func words(_ item: MBSkinItem, _ owned: Set<String>) -> some View {
        VStack(spacing: 0) {
            Text(item.title).storeText(.body)
            Text(note(item, owned)).storeText(.body, StoreLooks.isOwned(item.id, owned) ? MBStoreTone.soft : MBStoreTone.gold)
        }
        .multilineTextAlignment(.center)
        .minimumScaleFactor(0.8)
        .frame(maxWidth: .infinity)
    }

    private func frames(_ row: [MBSkinItem], lead: String) -> some View {
        GeometryReader { (g: GeometryProxy) in
            let count: CGFloat = CGFloat(max(1, row.count))
            let column: CGFloat = max(1, (g.size.width - MBStoreTone.gap * (count - 1)) / count)
            let base: CGFloat = min(column, Self.widest)
            HStack(spacing: MBStoreTone.gap) {
                ForEach(row) { (item: MBSkinItem) in
                    let big: Bool = item.id == lead
                    let width: CGFloat = base * (big ? Self.lift : 0.94)
                    StoreHomeFrame(backgroundID: item.id, width: width, height: width * Self.tall, ring: big ? MBStoreTone.gold : MBStoreTone.well)
                        .frame(width: column)
                }
            }
            .frame(width: g.size.width, height: g.size.height)
        }
        .frame(height: Self.widest * Self.lift * Self.tall)
    }
}

struct StoreFrontToday: View {
    var deals: [StoreDeal]
    var ends: Date
    var action: () -> Void

    var body: some View {
        if !deals.isEmpty {
            StoreFrontSection(label: "Today only. " + spoken, identifier: "store-door-offers", action: action) {
                StoreTodayShelf(deals: Array(deals.prefix(3)), ends: ends)
                    .padding(.horizontal, MB.Space.page)
            }
        }
    }

    private var spoken: String {
        deals.prefix(3).map { (d: StoreDeal) -> String in d.item.item.title + ", " + StoreText.gold(d.price) }.joined(separator: ". ")
    }
}

struct StoreFrontGold: View {
    @Environment(PurchaseManager.self) private var purchases
    @Environment(\.dynamicTypeSize) private var type
    private let session = StoreSession.shared

    var body: some View {
        let shown: (lead: GoldPack?, small: [GoldPack]) = StoreFront.gold(GoldStore.packs)
        let columns: Int = type.isAccessibilitySize ? 1 : max(1, shown.small.count)
        VStack(alignment: .leading, spacing: MB.Space.l) {
            if let lead = shown.lead { buying(lead) { featured(lead) } }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: MB.Space.s, alignment: .top), count: columns), spacing: MB.Space.s) {
                ForEach(shown.small) { (pack: GoldPack) in buying(pack) { small(pack) } }
            }
        }
        .padding(.horizontal, MB.Space.page)
        .padding(.vertical, MB.Space.l)
        .background { band }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Gold packs")
        .accessibilityIdentifier("store-gold-packs")
    }

    private func buying<Face: View>(_ pack: GoldPack, @ViewBuilder face: () -> Face) -> some View {
        let label: Face = face()
        return Button { MBHaptics.play(.tick); purchases.request(.goldPack(pack.id)) } label: { label.contentShape(Rectangle()) }
            .buttonStyle(MBPressStyle())
            .disabled(purchases.isBusy || purchases.price(.goldPack(pack.id)) == nil)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel([amount(pack), price(pack), bonus(pack)].filter { !$0.isEmpty }.joined(separator: ", "))
            .accessibilityAddTraits(.isButton)
            .accessibilityIdentifier("store-front-pack-" + pack.id)
    }

    private var band: some View {
        ZStack(alignment: .topTrailing) {
            LinearGradient(colors: [MBStoreTone.goldBandTop, MBStoreTone.goldBandBottom], startPoint: .top, endPoint: .bottom)
            MBStoreRays(color: MBStoreTone.goldRay, size: 460, strength: 0.45).offset(x: -90, y: 80)
        }
        .clipped()
        .accessibilityHidden(true)
    }

    private func amount(_ pack: GoldPack) -> String {
        StoreText.gold(GoldStore.totalGold(pack, firstPurchase: session.state.isFirst(pack)))
    }

    private func bonus(_ pack: GoldPack) -> String {
        session.state.isFirst(pack) ? "\(pack.gold.whole) + \(GoldStore.firstPurchaseBonus(pack).whole) first time" : ""
    }

    private func price(_ pack: GoldPack) -> String { purchases.priceText(.goldPack(pack.id)) }

    private func featured(_ pack: GoldPack) -> some View {
        HStack(spacing: MB.Space.s) {
            VStack(alignment: .leading, spacing: MB.Space.xs) {
                Text(amount(pack)).storeText(.title)
                if let extra = purchases.extraGold(pack) { Text(GoldCompare.line(extra)).storeText(.body) }
                if !bonus(pack).isEmpty { Text(bonus(pack)).storeText(.note, MBStoreTone.gold) }
                StoreFrontPill(text: price(pack)).padding(.top, MB.Space.xs)
            }
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            if !type.isAccessibilitySize {
                GoldPackPicture(pack: pack, size: 108).mbDrop(0.45, radius: 14, y: 8)
            }
        }
    }

    private func small(_ pack: GoldPack) -> some View {
        VStack(spacing: MB.Space.xs) {
            GoldPackPicture(pack: pack, size: 60)
            Text(amount(pack)).storeText(.name).lineLimit(1).minimumScaleFactor(0.7)
            if !bonus(pack).isEmpty { Text(bonus(pack)).storeText(.note, MBStoreTone.gold).lineLimit(2).minimumScaleFactor(0.7) }
            Spacer(minLength: 0)
            Text(price(pack)).storeText(.name, MBStoreTone.goldInk)
                .lineLimit(1).minimumScaleFactor(0.7)
                .padding(.horizontal, MB.Space.xxs)
                .frame(maxWidth: .infinity, minHeight: 32)
                .background(Capsule().fill(MBStoreTone.ink))
        }
        .multilineTextAlignment(.center)
        .padding(MB.Space.s)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .storeTile(fill: MBStoreTone.goldRay.opacity(0.14), edge: MBStoreTone.goldRay.opacity(0.4), radius: MBStoreTone.tileRadius)
    }
}

struct StoreStep: Identifiable {
    var tier: Int
    var reward: SeasonReward
    var id: Int { tier }

    static func upcoming(_ pass: SeasonPass, most: Int = 4) -> [StoreStep] {
        var out: [StoreStep] = []
        var tier: Int = pass.tier + 1
        while out.count < most && tier <= SeasonPass.tierCount {
            if let r = pass.reward(.premium, tier: tier) ?? pass.reward(.free, tier: tier) { out.append(StoreStep(tier: tier, reward: r)) }
            tier += 1
        }
        return out
    }
}

struct StoreFrontPass: View {
    var offer: OfferSummary
    var ready: Int
    var action: () -> Void
    @Environment(PurchaseManager.self) private var purchases
    @Environment(\.dynamicTypeSize) private var type
    @ObservedObject private var season = SeasonModel.shared

    private static let foot = "Every reward, Magnate Plus and other plans"

    static func mark(kind: OfferSummary.Kind, ready: Int, price: String) -> String {
        if ready > 0 { return ready == 1 ? "1 reward ready" : "\(ready) rewards ready" }
        return kind == .pass ? price : "Yours"
    }

    @ViewBuilder var body: some View {
        if offer.kind == .none {
            StoreRowLink(title: "Plans", note: "Magnate Plus and other plans", identifier: "store-door-plans", action: action)
                .padding(.horizontal, MB.Space.page)
                .padding(.top, MB.Space.xl)
        } else {
            let steps: [StoreStep] = StoreStep.upcoming(season.pass)
            let mark: String = Self.mark(kind: offer.kind, ready: ready, price: purchases.priceText(.seasonBundle))
            StoreFrontSection(label: [offer.title, mark, offer.fact, Self.foot].joined(separator: ", "), identifier: "store-door-plans", action: action) {
                VStack(alignment: .leading, spacing: MB.Space.m) {
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: MB.Space.s) { title; Spacer(minLength: MB.Space.s); StoreFrontPill(text: mark, gold: ready > 0).fixedSize() }
                        VStack(alignment: .leading, spacing: MB.Space.xs) { title; StoreFrontPill(text: mark, gold: ready > 0) }
                    }
                    Text(offer.fact).storeText(.note).fixedSize(horizontal: false, vertical: true)
                    if !steps.isEmpty {
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: MB.Space.s, alignment: .top), count: type.isAccessibilitySize ? 2 : steps.count), spacing: MB.Space.s) {
                            ForEach(steps) { (step: StoreStep) in tile(step, first: step.tier == steps.first?.tier) }
                        }
                    }
                    StoreFrontFoot(text: Self.foot)
                }
                .padding(.horizontal, MB.Space.page)
                .padding(.vertical, MB.Space.l)
                .background {
                    LinearGradient(colors: [MBStoreTone.passStart, MBStoreTone.passEnd], startPoint: .topLeading, endPoint: .bottomTrailing)
                }
            }
        }
    }

    private var title: some View {
        Text(offer.title).storeText(.section).fixedSize(horizontal: false, vertical: true)
    }

    private func tile(_ step: StoreStep, first: Bool) -> some View {
        VStack(spacing: MB.Space.xs) {
            PassPicture(reward: step.reward, size: 56)
                .frame(maxWidth: .infinity, minHeight: 68)
                .storeTile(fill: MBStoreTone.ink.opacity(0.12), edge: first ? MBStoreTone.gold : nil, radius: MBStoreTone.tileRadius)
            Text("Tier \(step.tier)").storeText(.note).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
    }
}

struct StoreFrontFoot: View {
    var text: String

    var body: some View {
        HStack(spacing: MB.Space.xs) {
            Text(text).storeText(.name).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: MB.Space.s)
            MBIconView(.chevron, size: 14, color: MBStoreTone.ink)
        }
    }
}
