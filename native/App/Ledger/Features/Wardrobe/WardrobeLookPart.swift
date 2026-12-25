import SwiftUI
import Countries
import GameCore
import Simulation

enum AppLookTab: String, CaseIterable, Hashable {
    case background = "Background", card = "Bank card"
}

struct WardrobeLookPart: View {
    @Binding var pending: PendingAction?
    @Binding var tryOn: TryOnRequest?
    @Binding var tab: AppLookTab
    @Binding var wanted: String?

    @Environment(GameStore.self) private var store
    @ObservedObject private var season = SeasonModel.shared
    @State private var pickedID: String?

    private var summary: SkinEquipSummary {
        SkinEquipSummary.make(season.pass, level: max(store.engine?.playerLevel.level ?? 1, AvatarModel.shared.bestLevel), ownsPass: season.premiumSeason != nil)
    }

    private func items(_ kind: AppLookTab) -> [WardrobeItem] {
        let s: SkinEquipSummary = summary
        let tiles: [SkinTile] = kind == .card ? s.cards : s.backgrounds
        let list: [WardrobeItem] = tiles.compactMap { (t: SkinTile) -> WardrobeItem? in
            guard let skin = MBSkinCatalog.item(t.id) ?? (t.id == MBSkinCatalog.defaultBackground.id ? MBSkinCatalog.defaultBackground : nil) else { return nil }
            return WardrobeItem(id: t.id, title: t.title, owned: t.owned, worn: t.equipped, how: t.unlockLine, source: .other, rarity: t.rarity,
                                art: .skin(skin), price: t.owned ? nil : t.price, theme: skin.theme ?? "")
        }
        return WardrobeOrder.sorted(list)
    }

    private func chosen(_ list: [WardrobeItem]) -> WardrobeItem? {
        list.first { (i: WardrobeItem) -> Bool in i.id == pickedID } ?? list.first { (i: WardrobeItem) -> Bool in i.worn } ?? list.first
    }

    var body: some View {
        let list: [WardrobeItem] = items(tab)
        let picked: WardrobeItem? = chosen(list)
        LookEditor(item: picked, onUse: { use(picked) }, onBuy: { buy(picked) }) {
            HomeLookPreview(backgroundID: previewBackground(picked), cardID: previewCard(picked))
                .id(previewBackground(picked) + previewCard(picked))
                .transition(.opacity)
                .animation(MBMotion.fade, value: picked?.id)
        } tabs: {
            MBSegmented(selection: $tab, items: AppLookTab.allCases, title: { (t: AppLookTab) -> String in t.rawValue }, style: .tabs, label: "Look of Home",
                        identifier: { (t: AppLookTab) -> String in "wardrobe-look-" + t.rawValue })
        } choices: {
            LookChoiceRow(items: list, pickedID: picked?.id, onPick: { (i: WardrobeItem) in pickedID = i.id })
                .id(tab)
        }
        .onChange(of: tab) { _, _ in pickedID = nil }
        .onChange(of: wanted, initial: true) { _, id in
            guard let id else { return }
            pickedID = id
            wanted = nil
        }
    }

    private func previewBackground(_ picked: WardrobeItem?) -> String {
        if tab == .background, let picked { return picked.id }
        return PlayerLook.equippedBackgroundID()
    }

    private func previewCard(_ picked: WardrobeItem?) -> String {
        if tab == .card, let picked { return picked.id }
        return MBSkinCatalog.skin(season.pass.equipped[SeasonReward.Kind.bankCard.rawValue]).id
    }

    private func buy(_ item: WardrobeItem?) {
        guard let item, let request = TryOnRequest(itemID: item.id) else { return }
        tryOn = request
    }

    private func use(_ item: WardrobeItem?) {
        guard let item, item.owned else { return }
        MBHaptics.play(.select)
        MBSound.play(.tap)
        season.equip(item.id, replacing: true)
        pickedID = nil
    }
}

struct HomeLookPreview: View {
    var backgroundID: String
    var cardID: String
    @Environment(GameStore.self) private var store

    private static let panelTop: CGFloat = 156
    private static let cardFull: CGFloat = 362
    private static let cardShown: CGFloat = 216

    var body: some View {
        let e: GameEngine? = store.engine
        let card = MBGlossCardSummary(label: "Net worth", amount: e?.netWorth.total ?? 0, currency: e?.homeCurrency ?? MBSample.currency,
                                      change: nil, changeShare: nil, changeCaption: "", cash: e?.state.accountBalance ?? 0,
                                      digits: e.map { (g: GameEngine) -> String in HomeSummary.cardDigits(g) } ?? "0000", spoken: "Net worth")
        return ZStack(alignment: .top) {
            LookBackdrop(backgroundID: backgroundID)
            WorthCard(cardID: cardID, summary: card, width: Self.cardFull, openRecords: {}, openBank: {})
                .fixedSize(horizontal: false, vertical: true)
                .scaleEffect(Self.cardShown / Self.cardFull, anchor: .top)
                .frame(width: Self.cardShown, alignment: .top)
                .allowsHitTesting(false)
                .padding(.top, MB.Space.stageFoot)
            LookMiniPanel(backgroundID: backgroundID, height: 372 - Self.panelTop)
                .padding(.top, Self.panelTop)
        }
        .frame(width: 240, height: 372)
        .clipShape(RoundedRectangle(cornerRadius: MB.Radius.stage, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: MB.Radius.stage, style: .continuous).strokeBorder(LookTone.white.color.opacity(0.2), lineWidth: 2))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Preview of Home with " + MBSkinCatalog.background(backgroundID).title + " and " + MBSkinCatalog.skin(cardID).title)
        .accessibilityIdentifier("skin-preview")
    }
}
