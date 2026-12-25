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

    static let backgroundsHeading = "Home backgrounds"

    static func isOwned(_ id: String, _ owned: Set<String>) -> Bool {
        owned.contains(id) || GoldCosmetics.cosmetic(id)?.source == .free
    }

    static func shelf(_ items: [MBSkinItem], owned: Set<String>) -> [MBSkinItem] {
        items.filter { isOwned($0.id, owned) } + items.filter { !isOwned($0.id, owned) }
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
    @Environment(\.dynamicTypeSize) private var type
    @ObservedObject private var season = SeasonModel.shared

    private var columns: [GridItem] {
        let count: Int = type.isAccessibilitySize ? 1 : part == .cards ? 3 : 2
        return Array(repeating: GridItem(.flexible(), spacing: MBStoreTone.gap, alignment: .top), count: count)
    }

    var body: some View {
        let owned: Set<String> = LookKit.ownedLooks(level: AvatarModel.shared.bestLevel)
        let items: [MBSkinItem] = part == .cards ? StoreLooks.bankCards : StoreLooks.shelf(StoreLooks.backgrounds, owned: owned)
        let worn: String? = season.pass.equipped[(part == .cards ? SeasonReward.Kind.bankCard : SeasonReward.Kind.screenBackground).rawValue]
        return LazyVGrid(columns: columns, spacing: MBStoreTone.gap) {
            ForEach(items) { (item: MBSkinItem) in
                tile(item, owned: StoreLooks.isOwned(item.id, owned), worn: item.id == worn)
            }
        }
    }

    private func tile(_ item: MBSkinItem, owned: Bool, worn: Bool) -> some View {
        let price: Int? = StoreLooks.price(item.id)
        let note: String = worn ? "In use" : owned ? "Yours" : price.map { StoreText.gold($0) } ?? StoreLooks.how(item.id)
        return Button { open(item.id) } label: {
            VStack(spacing: MB.Space.xs) {
                picture(item)
                VStack(spacing: 0) {
                    Text(item.title).storeText(.name).lineLimit(2).multilineTextAlignment(.center)
                    Text(note).storeText(.note, owned ? MBStoreTone.soft : MBStoreTone.gold).multilineTextAlignment(.center)
                    if part == .backdrops { Text(item.rarity.title).storeText(.note, item.rarity.color) }
                }
                .padding(.horizontal, MB.Space.xs)
                .padding(.vertical, MB.Space.xs)
                .frame(maxWidth: .infinity)
                .background(foot(item.id))
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity)
            .storeTile(edge: worn ? MBStoreTone.gold : nil, radius: MBStoreTone.tileRadius)
        }
        .buttonStyle(MBPressStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(item.title + (part == .cards ? " bank card, " : " backdrop, ") + note)
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("skin-" + item.id)
    }

    private func foot(_ id: String) -> Color {
        guard part == .backdrops else { return Color.clear }
        let tone: LookTone = LookTone.of(id)
        return tone.isDark ? tone.ground.color : tone.accent.over(LookRGB(0x0A1220), alpha: 0.22).color
    }

    @ViewBuilder private func picture(_ item: MBSkinItem) -> some View {
        GeometryReader { (g: GeometryProxy) in
            if part == .cards {
                BankCardFace(cardID: item.id, balance: "", digits: "", width: max(1, g.size.width - 2 * MB.Space.xs), holder: StorePlayer.name)
                    .frame(width: g.size.width, height: g.size.height)
            } else if let r = SeasonRewards.item(item.id) {
                StorePrizeArt(reward: r, width: g.size.width, height: g.size.height)
                    .frame(width: g.size.width, height: g.size.height)
                    .clipped()
            }
        }
        .aspectRatio(part == .cards ? 1.45 : 1, contentMode: .fit)
        .accessibilityHidden(true)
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

    static let cardShare: CGFloat = 0.6
    static let panelShare: CGFloat = 0.32

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: MBStoreTone.radius, style: .continuous)
        let card: String = MBSkinCatalog.skin(season.pass.equipped[SeasonReward.Kind.bankCard.rawValue]).id
        return ZStack(alignment: .top) {
            if let r = SeasonRewards.item(backgroundID) { StorePrizeArt(reward: r, width: width, height: height) }
            BankCardFace(cardID: card, balance: "", digits: "", width: width * Self.cardShare, holder: StorePlayer.name)
                .padding(.top, height * 0.22)
            LookMiniPanel(backgroundID: backgroundID, height: height * Self.panelShare)
                .frame(maxHeight: .infinity, alignment: .bottom)
        }
        .frame(width: width, height: height)
        .clipShape(shape)
        .overlay(shape.strokeBorder(ring, lineWidth: 3))
    }
}
