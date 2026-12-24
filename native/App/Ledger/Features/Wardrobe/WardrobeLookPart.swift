import SwiftUI
import Countries
import GameCore
import Simulation

enum AppLookTab: String, CaseIterable, Hashable {
    case background = "Background", card = "Bank card", order = "Order"
}

struct WardrobeLookPart: View {
    @Binding var pending: PendingAction?
    @Binding var tryOn: TryOnRequest?

    @Environment(GameStore.self) private var store
    @ObservedObject private var season = SeasonModel.shared
    @State private var tab: AppLookTab = .background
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
        let list: [WardrobeItem] = tab == .order ? [] : items(tab)
        let picked: WardrobeItem? = chosen(list)
        LookEditor(item: picked, heading: "Order of Home", onUse: { use(picked) }, onBuy: { buy(picked) }) {
            HomeLookPreview(backgroundID: previewBackground(picked), cardID: previewCard(picked))
                .id(previewBackground(picked) + previewCard(picked))
                .transition(.opacity)
                .animation(MBMotion.fade, value: picked?.id)
        } tabs: {
            MBSegmented(selection: $tab, items: AppLookTab.allCases, title: { (t: AppLookTab) -> String in t.rawValue }, style: .tabs, label: "Look of Home",
                        identifier: { (t: AppLookTab) -> String in "wardrobe-look-" + t.rawValue })
        } choices: {
            if tab == .order {
                HomeOrderEditor()
            } else {
                LookChoiceRow(items: list, pickedID: picked?.id, onPick: { (i: WardrobeItem) in pickedID = i.id })
                    .id(tab)
            }
        }
        .onChange(of: tab) { _, _ in pickedID = nil }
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

    private static let panelTop: CGFloat = 260

    var body: some View {
        let look: PlayerLook = PlayerLook.forBackground(id: backgroundID)
        let e: GameEngine? = store.engine
        let currency: Currency? = e?.homeCurrency
        let worth: String = e.map { (g: GameEngine) -> String in g.homeCurrency.compact(g.netWorth.total) } ?? ""
        let balance: String = e.map { (g: GameEngine) -> String in g.homeCurrency.amount(g.state.accountBalance) } ?? (currency?.amount(0) ?? "")
        let digits: String = e.map { (g: GameEngine) -> String in HomeSummary.cardDigits(g) } ?? "0000"
        return ZStack(alignment: .top) {
            LookBackdrop(backgroundID: backgroundID)
            VStack(alignment: .leading, spacing: MB.Space.xs) {
                Text("Net worth").font(MBFont.fixed(size: 11, weight: 500))
                Text(worth).font(MBFont.fixed(size: 22, weight: 300)).lineLimit(1).minimumScaleFactor(0.6)
                BankCardFace(cardID: cardID, balance: balance, digits: digits, width: 212)
                    .padding(.top, MB.Space.l)
                Spacer(minLength: 0)
            }
            .foregroundStyle(LookTone.white.color)
            .padding(.horizontal, MB.Space.l)
            .padding(.top, MB.Space.stageFoot)
            VStack(spacing: MB.Space.m) {
                HStack(spacing: 0) {
                    ForEach(0..<4, id: \.self) { _ in
                        Circle().fill(look.tile).frame(width: 30, height: 30).frame(maxWidth: .infinity)
                    }
                }
                Capsule().fill(look.accent).frame(height: 22)
                RoundedRectangle(cornerRadius: MB.Radius.thumb).fill(look.tile).frame(height: 40)
            }
            .padding(MB.Space.l)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .background(UnevenRoundedRectangle(topLeadingRadius: 20, topTrailingRadius: 20, style: .continuous).fill(look.panel))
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

struct HomeOrderEditor: View {
    private let store: HomeLayoutStore = HomeLayoutStore.shared

    var body: some View {
        let layout: HomeLayout = store.layout
        VStack(spacing: MB.Space.s) {
            ForEach(Array(layout.order.enumerated()), id: \.element.id) { (n: Int, part: HomePart) in
                row(part, position: n, layout: layout)
            }
            Text("Money warnings always show.").mbText(.caption, color: MB.inkSoft)
            Button("Reset") {
                MBHaptics.play(.tick)
                withAnimation(MBMotion.enter) { store.reset() }
            }
            .buttonStyle(MBSecondaryButtonStyle(size: .regular))
            .disabled(layout == HomeLayout.standard)
            .accessibilityIdentifier("home-order-reset")
        }
    }

    private func row(_ part: HomePart, position: Int, layout: HomeLayout) -> some View {
        let hidden: Bool = layout.hidden.contains(part)
        return HStack(spacing: MB.Space.xs) {
            MBIconView(.grid, size: 14, color: MB.inkFaint).accessibilityHidden(true)
            Text(part.title)
                .mbText(.name, color: hidden ? MB.inkFaint : MB.ink)
                .frame(maxWidth: .infinity, alignment: .leading)
            step(.chevron, turn: -90, "Move \(part.title) up", "home-order-up-" + part.rawValue, off: position == 0) { move(part, -1) }
            step(.chevron, turn: 90, "Move \(part.title) down", "home-order-down-" + part.rawValue, off: position == layout.order.count - 1) { move(part, 1) }
            step(hidden ? .plus : .minus, turn: 0, (hidden ? "Show " : "Hide ") + part.title, "home-order-hide-" + part.rawValue, off: false) { toggle(part) }
        }
        .padding(.leading, MB.Space.m)
        .padding(.trailing, MB.Space.xs)
        .frame(minHeight: 52)
        .background(RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous).fill(MB.well))
        .draggable(part.rawValue)
        .dropDestination(for: String.self) { (dropped: [String], _: CGPoint) -> Bool in
            guard let id = dropped.first, let moving = HomePart(rawValue: id), let from = store.layout.order.firstIndex(of: moving) else { return false }
            move(moving, position - from)
            return true
        }
        .accessibilityElement(children: .contain)
    }

    private func step(_ icon: MBIcon, turn: Double, _ label: String, _ id: String, off: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            MBIconView(icon, size: 14, color: off ? MB.inkFaint : MB.ink)
                .rotationEffect(.degrees(turn))
                .frame(width: MB.Space.touch, height: MB.Space.touch)
                .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
        .disabled(off)
        .accessibilityLabel(label)
        .accessibilityIdentifier(id)
    }

    private func move(_ part: HomePart, _ step: Int) {
        var next: HomeLayout = store.layout
        next.move(part, by: step)
        MBHaptics.play(.select)
        withAnimation(MBMotion.enter) { store.save(next) }
    }

    private func toggle(_ part: HomePart) {
        var next: HomeLayout = store.layout
        next.toggle(part)
        MBHaptics.play(.select)
        withAnimation(MBMotion.enter) { store.save(next) }
    }
}
