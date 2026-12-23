import SwiftUI
import Simulation
import Countries

extension GameStore {
    static func skinPreviewCard(engine: GameEngine?) -> MBBankCardSummary {
        if let e = engine { return HomeSummary.makeNetWorth(e, liveCount: e.state.liveCompanies.count).card }
        let code: String = Locale.current.currency?.identifier ?? "GBP"
        let countries: [Country] = ((try? CountryBook.bundled())?.countries) ?? []
        let country: Country? = countries.first { (c: Country) -> Bool in c.currencyCode == code } ?? countries.first
        let currency: Currency = country.map { (c: Country) -> Currency in Currency(country: c, rates: ExchangeRates()) } ?? MBSample.currency
        return MBBankCardSummary(label: "Net worth", amount: 0, currency: currency, changeMonth: nil, changeWeek: nil, numberLine: "",
                                 holder: ProfileLocal.shared.shown(""), holderCaption: "HOLDER", expCaption: "EXP", expText: "",
                                 spoken: "Net worth")
    }
}

struct SkinFace: View {
    @Environment(GameStore.self) private var store: GameStore?
    var item: MBSkinItem
    var width: CGFloat

    var body: some View {
        switch item.kind {
        case .bankCard:
            MBBankCard(summary: GameStore.skinPreviewCard(engine: store?.engine), style: .net, skin: MBSkinCatalog.skin(item.id))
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
            .mbGlow(item.rarity.color.opacity(0.5), radius: width * 0.12)
        }
    }
}

struct SkinShelfSection: View {
    var preview: (SeasonReward) -> Void

    private var sold: [MBSkinItem] {
        (MBSkinCatalog.cards + MBSkinCatalog.backgrounds).filter { (i: MBSkinItem) -> Bool in
            if case .store = i.source { return true }
            return false
        }
    }

    var body: some View {
        let owned: Set<String> = LookKit.ownedLooks(level: AvatarModel.shared.bestLevel)
        VStack(alignment: .leading, spacing: MB.Space.xl) {
            row("Card skins", sold.filter { $0.kind == .bankCard }, owned: owned)
            row("Backgrounds", sold.filter { $0.kind == .screenBackground }, owned: owned)
        }
    }

    @ViewBuilder private func row(_ title: String, _ items: [MBSkinItem], owned: Set<String>) -> some View {
        if !items.isEmpty {
            VStack(alignment: .leading, spacing: MB.Space.s) {
                StoreSectionHeader(title: title)
                LazyVGrid(columns: [GridItem(.flexible(), spacing: MB.Space.gutter), GridItem(.flexible())], spacing: MB.Space.gutter) {
                    ForEach(items) { (i: MBSkinItem) in tile(i, owned: owned.contains(i.id)) }
                }
            }
        }
    }

    private func tile(_ i: MBSkinItem, owned: Bool) -> some View {
        let cosmetic: GoldCosmetic? = GoldCosmetics.cosmetic(i.id)
        return StoreCard(name: i.title, rarity: i.rarity, art: .cover(aspect: i.kind == .bankCard ? 1.45 : 0.8),
                         price: cosmetic.flatMap { (c: GoldCosmetic) -> Int? in StoreRotation.price(c) }.map { (gold: Int) -> StorePricePill in StorePricePill(gold: gold) },
                         owned: owned,
                         action: {
                             guard let r = cosmetic?.item ?? SeasonRewards.item(i.id) else { return }
                             MBHaptics.play(.tick)
                             preview(r)
                         }) {
            if let r = cosmetic?.item ?? SeasonRewards.item(i.id) { CosmeticScene(reward: r, rarity: i.rarity) }
        }
        .accessibilityHint("Opens a full-screen preview")
        .accessibilityIdentifier("skin-" + i.id)
    }
}
