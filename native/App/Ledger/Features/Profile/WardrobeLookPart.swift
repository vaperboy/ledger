import SwiftUI
import Simulation

enum AppLookTab: String, CaseIterable, Hashable {
    case background = "Background", card = "Bank card"
}

struct WardrobeLookPart: View {
    @Binding var pending: PendingAction?
    @Binding var tryOn: TryOnRequest?

    @Environment(GameStore.self) private var store
    @ObservedObject private var season = SeasonModel.shared
    @State private var tab: AppLookTab = .background
    @State private var pickedID: String?

    private var summary: SkinEquipSummary {
        SkinEquipSummary.make(season.pass, level: store.engine?.playerLevel.level ?? 1, ownsPass: season.premiumSeason != nil)
    }

    private var items: [WardrobeItem] {
        let s: SkinEquipSummary = summary
        let tiles: [SkinTile] = tab == .card ? s.cards : s.backgrounds
        return tiles.compactMap { (t: SkinTile) -> WardrobeItem? in
            guard let skin = MBSkinCatalog.item(t.id) ?? (t.id == MBSkinCatalog.defaultBackground.id ? MBSkinCatalog.defaultBackground : nil) else { return nil }
            return WardrobeItem(id: t.id, title: t.title, owned: t.owned, worn: t.equipped, how: t.unlockLine, source: .other, rarity: t.rarity, art: .skin(skin), price: t.owned ? nil : t.price)
        }
    }

    private var picked: WardrobeItem? {
        let list: [WardrobeItem] = items
        return list.first { (i: WardrobeItem) -> Bool in i.id == pickedID } ?? list.first { (i: WardrobeItem) -> Bool in i.worn } ?? list.first
    }

    var body: some View {
        WardrobePane {
            VStack(spacing: MB.Space.m) {
                preview(picked)
                WardrobeActionRow(item: picked, onUse: { use() }, onBuy: { buy() }, onTakeOff: {})
            }
        } rest: {
            VStack(spacing: MB.Space.m) {
            MBSegmented(selection: $tab, items: AppLookTab.allCases, title: { (t: AppLookTab) -> String in t.rawValue }, style: .tabs, label: "Look of the app",
                        identifier: { (t: AppLookTab) -> String in "wardrobe-look-" + t.rawValue })
            WardrobeGrid(items: items, pickedID: picked?.id, onPick: { (i: WardrobeItem) in pickedID = i.id })
            }
        }
        .onChange(of: tab) { _, _ in pickedID = nil }
    }

    @ViewBuilder private func preview(_ item: WardrobeItem?) -> some View {
        Group {
            if let item, case .skin(let skin) = item.art {
                if tab == .card { cardPreview(skin) } else { BackgroundSample(item: skin) }
            }
        }
        .id(item?.id ?? "")
        .transition(.opacity)
        .animation(MBMotion.fade, value: item?.id)
        .frame(maxWidth: .infinity)
        .accessibilityIdentifier("skin-preview")
    }

    @ViewBuilder private func cardPreview(_ skin: MBSkinItem) -> some View {
        if let e = store.engine {
            MBBankCard(summary: HomeSummary.makeNetWorth(e, liveCount: e.state.liveCompanies.count).card, style: .net, skin: MBSkinCatalog.skin(skin.id))
        }
    }

    private func buy() {
        guard let item = picked, let request = TryOnRequest(itemID: item.id) else { return }
        tryOn = request
    }

    private func use() {
        guard let item = picked, item.owned else { return }
        MBHaptics.play(.select)
        MBSound.play(.tap)
        season.equip(item.id, replacing: true)
        pickedID = nil
    }
}

struct BackgroundSample: View {
    var item: MBSkinItem

    var body: some View {
        ZStack(alignment: .top) {
            MBGround(background: item)
            VStack(alignment: .leading, spacing: MB.Space.s) {
                Text("Your companies").mbText(.cardTitle, color: MB.ink)
                Text("Text placed straight on the picture").mbText(.caption, color: MB.inkSoft)
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text("Sample card").mbText(.name, color: MB.ink)
                    Text("Sales this week").mbText(.caption, color: MB.inkSoft)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .mbCard(lift: .flat)
            }
            .padding(MB.Space.l)
        }
        .environment(\.mbScreenBackground, item)
        .environment(\.mbCompanyBackdrop, nil)
        .frame(height: 170)
        .clipShape(RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous).strokeBorder(MB.cardHair, lineWidth: MB.Stroke.hair))
    }
}
