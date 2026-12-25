import SwiftUI
import Simulation

enum StoreLooks {
    static var bankCards: [MBSkinItem] {
        MBSkinCatalog.cards.filter { (item: MBSkinItem) -> Bool in
            guard let c = GoldCosmetics.cosmetic(item.id) else { return false }
            return c.source != .event && c.source != .season
        }
        .sorted { (a: MBSkinItem, b: MBSkinItem) -> Bool in price(a.id) != nil && price(b.id) == nil }
    }

    static var backgrounds: [MBSkinItem] {
        MBSkinCatalog.backgrounds.filter { $0.id != MBSkinCatalog.defaultBackground.id }
            .sorted { (a: MBSkinItem, b: MBSkinItem) -> Bool in price(a.id) != nil && price(b.id) == nil }
    }

    static func price(_ id: String) -> Int? {
        guard let c = GoldCosmetics.cosmetic(id), c.source == .store else { return nil }
        return StoreRotation.price(c)
    }

    @MainActor static func homeFigures(_ engine: GameEngine?) -> (balance: String, digits: String) {
        let card: MBBankCardSummary = GameStore.skinPreviewCard(engine: engine)
        guard let engine else { return (card.currency.amount(0), "0000") }
        return (card.currency.amount(engine.state.accountBalance), HomeSummary.cardDigits(engine))
    }

    static func featuredMiddle(_ items: [MBSkinItem]) -> [MBSkinItem] {
        guard items.count > 1 else { return items }
        return [items[1], items[0]] + items.dropFirst(2)
    }

    @MainActor static func how(_ id: String) -> String {
        guard let r = SeasonRewards.item(id) else { return "Not available yet" }
        return WardrobeSummary.how(r)
    }
}

struct StoreLookShelf: View {
    enum Part { case cards, backdrops }

    var part: Part
    var tryOn: (SeasonReward) -> Void
    @State private var index = 0
    @Environment(GameStore.self) private var store: GameStore?

    private static let glowHeight: CGFloat = 404
    private static let fanHeight: CGFloat = 176

    var body: some View {
        let owned: Set<String> = LookKit.ownedLooks(level: AvatarModel.shared.bestLevel)
        Group {
            switch part {
            case .cards:
                cards(StoreLooks.bankCards, owned: owned)
                    .padding(.vertical, MB.Space.l)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(alignment: .top) { glow }
            case .backdrops:
                grounds(StoreLooks.featuredMiddle(StoreLooks.backgrounds), featured: StoreLooks.backgrounds.first?.id, owned: owned)
                    .padding(.top, MB.Space.l)
                    .frame(maxWidth: .infinity, alignment: .leading)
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
                    MBStoreRays(color: MBStoreTone.lookRay, size: 560, strength: 0.4).offset(y: -62)
                    RadialGradient(colors: [MBStoreTone.lookRay.opacity(0.45), .clear], center: .center, startRadius: 0, endRadius: 190)
                        .offset(y: -62)
                    LinearGradient(stops: [.init(color: MBStoreTone.navy.opacity(0.75), location: 0),
                                           .init(color: MBStoreTone.navy.opacity(0.6), location: 0.14),
                                           .init(color: MBStoreTone.navy.opacity(0), location: 0.26)], startPoint: .top, endPoint: .bottom)
                }
            }
            .clipped()
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    private func isOwned(_ id: String, _ owned: Set<String>) -> Bool {
        owned.contains(id) || GoldCosmetics.cosmetic(id)?.source == .free
    }

    private func heading(_ text: String, face: MBStoreFace) -> some View {
        Text(text).storeText(face)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .padding(.horizontal, MBStoreTone.side)
            .accessibilityAddTraits(.isHeader)
    }

    @ViewBuilder private func cards(_ items: [MBSkinItem], owned: Set<String>) -> some View {
        if !items.isEmpty {
            let at: Int = min(index, items.count - 1)
            let shown: MBSkinItem = items[at]
            VStack(alignment: .leading, spacing: MB.Space.l) {
                heading("Cards worth showing", face: .title)
                fan(items, at: at)
                    .background { homeGround }
                cardFacts(shown, owned: isOwned(shown.id, owned))
            }
        }
    }

    @ViewBuilder private var homeGround: some View {
        if let home = SeasonRewards.item(PlayerLook.equippedBackgroundID()) {
            Color.clear
                .overlay { BackdropPicture(reward: home, tall: true, moving: false) }
                .overlay(MBStoreTone.navy.opacity(0.3))
                .clipShape(RoundedRectangle(cornerRadius: MBStoreTone.radius, style: .continuous))
                .padding(.horizontal, MB.Space.page)
                .padding(.vertical, -MB.Space.s)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }

    private func fan(_ items: [MBSkinItem], at: Int) -> some View {
        ZStack {
            if items.count > 2 { side(items, (at + items.count - 1) % items.count, angle: -15, x: -98) }
            if items.count > 1 { side(items, (at + 1) % items.count, angle: 15, x: 98) }
            front(items[at])
        }
        .frame(maxWidth: .infinity)
        .frame(height: Self.fanHeight)
        .clipped()
        .gesture(DragGesture(minimumDistance: 24).onEnded { (value: DragGesture.Value) in
            guard abs(value.translation.width) > abs(value.translation.height) else { return }
            let step: Int = value.translation.width < 0 ? 1 : items.count - 1
            MBHaptics.play(.select)
            withAnimation(MBMotion.enter) { index = (at + step) % items.count }
        })
    }

    private func front(_ item: MBSkinItem) -> some View {
        let figures: (balance: String, digits: String) = StoreLooks.homeFigures(store?.engine)
        return Button { open(item.id) } label: {
            BankCardFace(cardID: item.id, balance: figures.balance, digits: figures.digits, width: 240, holder: StorePlayer.name)
                .mbDrop(0.45, radius: 16, y: 10)
        }
        .buttonStyle(MBPressStyle())
        .accessibilityLabel(item.title + " bank card")
        .accessibilityHint("Opens a preview")
        .accessibilityIdentifier("skin-" + item.id)
    }

    private func side(_ items: [MBSkinItem], _ i: Int, angle: Double, x: CGFloat) -> some View {
        Button { MBHaptics.play(.select); withAnimation(MBMotion.enter) { index = i } } label: {
            BankCardFace(cardID: items[i].id, balance: "", digits: "", width: 190)
        }
        .buttonStyle(MBPressStyle())
        .rotationEffect(.degrees(angle))
        .offset(x: x, y: 15)
        .accessibilityLabel("Show the " + items[i].title + " bank card")
        .accessibilityIdentifier("skin-side-" + items[i].id)
    }

    private func cardFacts(_ item: MBSkinItem, owned: Bool) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: MB.Space.l) {
                cardName(item)
                Spacer(minLength: MB.Space.s)
                cardAction(item, owned: owned)
            }
            VStack(alignment: .leading, spacing: MB.Space.s) {
                cardName(item)
                cardAction(item, owned: owned)
            }
        }
        .padding(.horizontal, MBStoreTone.side)
    }

    private func cardName(_ item: MBSkinItem) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xxs) {
            Text(item.title).storeText(.button)
            Text(item.rarity.title).storeText(.body, item.rarity.color)
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder private func cardAction(_ item: MBSkinItem, owned: Bool) -> some View {
        if owned {
            Button("Yours") { open(item.id) }
                .buttonStyle(MBStoreQuietButtonStyle())
        } else if let price = StoreLooks.price(item.id) {
            Button { open(item.id) } label: { StoreCoinLabel(lead: "Get it for", amount: price) }
                .buttonStyle(MBStoreGoldButtonStyle(height: 50))
                .accessibilityIdentifier("store-card-buy")
        } else {
            Text(StoreLooks.how(item.id)).storeText(.body, MBStoreTone.gold)
                .multilineTextAlignment(.trailing)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    @ViewBuilder private func grounds(_ items: [MBSkinItem], featured: String?, owned: Set<String>) -> some View {
        if !items.isEmpty {
            VStack(alignment: .leading, spacing: MB.Space.l) {
                heading("Your Home could be here", face: .section)
                ScrollView(.horizontal) {
                    HStack(alignment: .top, spacing: MB.Space.page) {
                        ForEach(items) { (item: MBSkinItem) in preview(item, big: item.id == featured, owned: isOwned(item.id, owned)) }
                    }
                    .padding(.horizontal, MBStoreTone.side)
                    .padding(.vertical, MB.Space.xs)
                }
                .scrollIndicators(.hidden)
                .scrollClipDisabled()
            }
        }
    }

    private func preview(_ item: MBSkinItem, big: Bool, owned: Bool) -> some View {
        let price: Int? = StoreLooks.price(item.id)
        let note: String = owned ? "Yours" : price.map { StoreText.gold($0) } ?? StoreLooks.how(item.id)
        let width: CGFloat = big ? 134 : 116
        return Button { open(item.id) } label: {
            VStack(spacing: MB.Space.m) {
                StoreHomeFrame(backgroundID: item.id, width: width, height: big ? 232 : 202, ring: big ? MBStoreTone.gold : MB.swatch(0x33415A))
                VStack(spacing: 0) {
                    Text(item.title).storeText(.body).multilineTextAlignment(.center)
                    LookDots(backgroundID: item.id).padding(.vertical, MB.Space.xxs)
                    Text(note).storeText(.body, MBStoreTone.gold).multilineTextAlignment(.center)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(width: width)
        }
        .buttonStyle(MBPressStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(item.title + " Home background, " + note)
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("skin-" + item.id)
    }

    private func open(_ id: String) {
        guard let r = SeasonRewards.item(id) else { return }
        MBHaptics.play(.tick)
        tryOn(r)
    }
}

struct StoreHomeFrame: View {
    var backgroundID: String
    var width: CGFloat
    var height: CGFloat
    var ring: Color
    @ObservedObject private var season = SeasonModel.shared

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: MBStoreTone.radius, style: .continuous)
        let card: String = MBSkinCatalog.skin(season.pass.equipped[SeasonReward.Kind.bankCard.rawValue]).id
        return ZStack(alignment: .top) {
            if let r = SeasonRewards.item(backgroundID) { StorePrizeArt(reward: r, width: width, height: height) }
            BankCardFace(cardID: card, balance: "", digits: "", width: width * 0.8, holder: StorePlayer.name)
                .padding(.top, height * 0.22)
            LookMiniPanel(backgroundID: backgroundID, height: height * 0.46)
                .frame(maxHeight: .infinity, alignment: .bottom)
        }
        .frame(width: width, height: height)
        .clipShape(shape)
        .overlay(shape.strokeBorder(ring, lineWidth: 3))
    }
}
