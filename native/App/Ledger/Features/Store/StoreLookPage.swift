import SwiftUI
import Simulation

extension View {
    func storeLookPage(_ id: Binding<String?>) -> some View {
        navigationDestination(item: id) { (shown: String) in StoreLookPage(id: shown, nested: true).storeGround() }
    }
}

struct StoreLookPage: View {
    var id: String
    var nested = false

    @Environment(GameStore.self) private var store
    @Environment(OnlineSession.self) private var online
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var season = SeasonModel.shared
    @ObservedObject private var local = ProfileLocal.shared
    @State private var swapped: String?
    @State private var pending: PendingAction?
    @State private var working = false
    @State private var failed = false
    @State private var tryOn: TryOnRequest?
    @State private var shortOfGold = false
    @State private var showPacks = false
    private let session = StoreSession.shared

    private var current: String { swapped ?? id }

    var body: some View {
        if let reward = SeasonRewards.item(current) ?? GoldCosmetics.cosmetic(current)?.item {
            page(reward)
        } else {
            MBStoreTone.navy.ignoresSafeArea()
        }
    }

    private func page(_ r: SeasonReward) -> some View {
        let rarity: MBRarity = MBRarity(GoldCosmetics.cosmetic(r.id)?.rarity ?? r.rarity ?? .common)
        let ground: Color = Self.ground(r)
        return ZStack {
            ground.ignoresSafeArea()
            painting(r).ignoresSafeArea()
            LinearGradient(colors: [.clear, .clear, ground.opacity(0.85), ground], startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()
                .allowsHitTesting(false)
            ScrollView {
                VStack(spacing: MB.Space.s) {
                    figure(r)
                    panel(r)
                }
                .padding(.horizontal, MB.Space.page)
                .padding(.bottom, MB.Space.m)
                .frame(maxWidth: 560)
                .frame(maxWidth: .infinity)
            }
            .scrollIndicators(.hidden)
            .defaultScrollAnchor(.bottom)
        }
        .mbScreen(title: r.title, subtitle: Self.kindWord(r) + ", " + rarity.title.lowercased(), accent: MBAccent.store)
        .environment(\.mbPlaceGround, .plain(ground))
        .cosmeticTryOn($tryOn)
        .mbConfirm($pending)
        .mbSheet(isPresented: $shortOfGold, title: "Not enough gold", detent: .page) {
            ShortOfGoldCard(needed: StorePrices().price(r.id) ?? 0, what: r.title, onFree: freeGold, onPacks: {
                shortOfGold = false
                StorePurchase.afterPopup { if nested { showPacks = true } else { store.openStoreGold() } }
            })
        }
        .goldPacksPage(isPresented: $showPacks)
        .task { await session.load() }
        .accessibilityIdentifier("store-look-page")
    }

    static func kindWord(_ r: SeasonReward) -> String {
        switch r.kind {
        case .bankCard: return "Bank card"
        case .screenBackground: return "Backdrop"
        case .backdrop: return r.fitsPlayerCard ? "Profile backdrop" : "Company backdrop"
        case .outfit: return "Clothes"
        case .hair: return "Hair"
        case .face: return "Face"
        case .skin: return "Skin"
        case .richListFlair: return "Emblem"
        default: return r.kindLabel
        }
    }

    static func effect(_ r: SeasonReward) -> String {
        switch r.kind {
        case .bankCard: return "It shows your money at the top of Home."
        case .screenBackground: return "It goes behind all pages except phone apps."
        case .backdrop: return r.fitsPlayerCard ? "It goes behind your profile." : "It goes behind the pages of one company."
        default: return r.effectLine.isEmpty ? r.detail : r.effectLine
        }
    }

    private static func ground(_ r: SeasonReward) -> Color {
        guard r.kind == .screenBackground else { return MBStoreTone.navy }
        let tone: LookTone = LookTone.of(r.id)
        return tone.isDark ? tone.ground.color : MBStoreTone.navy
    }

    private static func fillsThePage(_ r: SeasonReward) -> Bool { r.kind == .backdrop || r.kind == .screenBackground }

    @ViewBuilder private func painting(_ r: SeasonReward) -> some View {
        if !Self.fillsThePage(r) {
            StoreLookGround(strength: 0.2)
        } else if r.kind == .backdrop && !r.fitsPlayerCard {
            CosmeticScene(reward: r)
        } else {
            BackdropPicture(reward: r, tall: true, moving: false, crop: r.previewCrop)
        }
    }

    @ViewBuilder private func figure(_ r: SeasonReward) -> some View {
        if r.kind == .bankCard {
            Color.clear.frame(height: 40)
            card(r)
        } else if Self.fillsThePage(r) {
            Color.clear.frame(height: 260)
        } else if r.isWearable {
            HalfBodyAvatar(look: dressed(r), width: 260)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Your character wearing " + r.title)
        } else {
            CosmeticScene(reward: r)
                .frame(width: 260, height: 260)
                .clipShape(RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous))
                .padding(.vertical, MB.Space.l)
        }
    }

    private func card(_ r: SeasonReward) -> some View {
        let figures: (balance: String, digits: String) = store.homeCardFigures
        return BankCardFace(cardID: r.id, balance: figures.balance, digits: figures.digits, width: 300, holder: StorePlayer.name)
            .mbDrop(0.5, radius: 16, y: 10)
            .padding(.vertical, MB.Space.l)
    }

    private func dressed(_ r: SeasonReward) -> AvatarLook { Wearing.look(local.avatar, wearing: r) ?? local.avatar }

    private func owned(_ r: SeasonReward) -> Bool {
        if season.owns(r.id) { return true }
        if r.isWearable { return AvatarOwnership().owns(r.id) }
        return MBSkinCatalog.item(r.id)?.source == .free
    }

    private func worn(_ r: SeasonReward) -> Bool {
        if r.isWearable { return local.avatar == dressed(r) }
        let equipped: String? = season.pass.equipped[r.kind.rawValue]
        if r.kind == .bankCard { return (equipped ?? MBBankCardSkin.standard.id) == r.id }
        if r.kind == .screenBackground { return (equipped ?? MBSkinCatalog.defaultBackground.id) == r.id }
        return equipped == r.id
    }

    private func eventBox(_ r: SeasonReward) -> BoxKind? { session.eventBoxes.last { $0.items.contains(r.id) }?.kind }

    private func equippable(_ r: SeasonReward) -> Bool { r.isWearable || (r.kind.isEquippable && (r.fitsPlayerCard || r.kind != .backdrop)) }

    private func headline(_ r: SeasonReward) -> (title: String, line: String) {
        if owned(r) {
            var line: String = Self.effect(r)
            if r.kind == .bankCard && !worn(r) {
                let used: String = MBSkinCatalog.skin(season.pass.equipped[r.kind.rawValue]).title
                line += " Now you use " + used + "."
            }
            return (worn(r) ? (r.isWearable ? "You are wearing " + r.title : "You use " + r.title + " now") : r.title + " is yours", line)
        }
        if let good = StorePrices().good(r.id) { return (r.title + " costs " + StoreText.gold(good.price), Self.priceLine(good, have: session.gold)) }
        if let kind = eventBox(r), let set = EventBoxes.currentSet() { return ("Won in " + set.title + " boxes", TryOnStage.boxLine(r.id, kind: kind) ?? Self.effect(r)) }
        return (WardrobeSummary.how(r), Self.effect(r))
    }

    static func priceLine(_ good: GoldGood, have: Int) -> String {
        let mine: String = "You have " + StoreText.gold(have) + "."
        switch good {
        case .deal(let d) where d.basePrice > d.price: return "Today only, usually " + StoreText.gold(d.basePrice) + ". " + mine
        case .limited: return "On sale until the season ends. " + mine
        default: return mine
        }
    }

    private func panel(_ r: SeasonReward) -> some View {
        let words: (title: String, line: String) = headline(r)
        let places: [String] = TryOnSurface.list(r).filter { $0 != .item }.map { $0 == .company ? "a company page" : $0.rawValue }
        return VStack(spacing: MB.Space.s) {
            StoreHeadline(title: words.title, line: words.line)
            action(r)
            if !places.isEmpty {
                StoreRowLink(title: "See it on", trailing: places.formatted(.list(type: .and)), identifier: "look-see-on") { tryOn = TryOnRequest(r) }
            }
            StoreMoreLooks(shown: r) { (next: String) in
                failed = false
                swapped = next
            }
            if owned(r) { LookSellLink(look: r.id, close: { dismiss() }) }
        }
    }

    @ViewBuilder private func action(_ r: SeasonReward) -> some View {
        if owned(r) {
            if !worn(r) && equippable(r) {
                gold(TryOnStage.useTitle(r), identifier: "look-use") { use(r) }
            }
        } else if let good = StorePrices().good(r.id) {
            if failed { Text("It did not work. No gold was taken.").storeText(.note, MBStoreTone.urgent) }
            if working {
                gold("Buying", identifier: "look-buying") {}.disabled(true)
            } else if !session.adminPowers && session.available < good.price {
                gold("Get " + StoreText.gold(good.price - session.available) + " more", identifier: "look-short") { shortOfGold = true }
            } else {
                gold("Buy for " + StoreText.gold(good.price), identifier: "look-buy") { buy(good) }
            }
        } else if let kind = eventBox(r), !nested {
            gold("See the box", identifier: "look-box") { store.push(.box(kind), hereWhenLocked: true) }
        }
    }

    private func gold(_ title: String, identifier: String, action: @escaping () -> Void) -> some View {
        Button(title) { MBHaptics.play(.tick); action() }
            .buttonStyle(MBStoreGoldButtonStyle(wide: true))
            .accessibilityIdentifier(identifier)
    }

    private func use(_ r: SeasonReward) {
        if r.isWearable {
            local.setAvatar(dressed(r))
        } else {
            _ = season.equip(r.id)
            if r.kind == .backdrop { season.equipProfileCard(nil) }
        }
        MBHaptics.play(.select)
        MBSound.play(.tap)
        LookSync.push(online)
    }

    private var freeGold: (() -> Void)? {
        guard !nested else { return nil }
        return {
            shortOfGold = false
            StorePurchase.afterPopup { store.push(.storePage(.freeGold)) }
        }
    }

    private func buy(_ good: GoldGood) {
        failed = false
        StorePurchase.ask(good, pending: $pending, priceShown: true, onShort: { (_: Int) in shortOfGold = true }, begin: { working = true }, then: { (ok: Bool) in
            working = false
            failed = !ok
            guard ok else { return }
            MBHaptics.play(.rewardRise)
            MBSound.play(.reward)
        })
    }
}

enum StoreMore {
    static let most = 8

    static func looks(like r: SeasonReward, event: [String]) -> [GoldCosmetic] {
        let pool: [GoldCosmetic] = event.contains(r.id)
            ? event.compactMap { (id: String) -> GoldCosmetic? in GoldCosmetics.cosmetic(id) }
            : GoldCosmetics.everything.filter { (c: GoldCosmetic) -> Bool in c.source == .store && c.item.kind == r.kind }
        return Array(pool.filter { (c: GoldCosmetic) -> Bool in c.id != r.id }.prefix(most))
    }
}

struct StoreMoreLooks: View {
    var shown: SeasonReward
    var pick: (String) -> Void

    var body: some View {
        let more: [GoldCosmetic] = StoreMore.looks(like: shown, event: StoreSession.shared.eventBoxes.last?.items ?? [])
        if !more.isEmpty {
            VStack(alignment: .leading, spacing: MB.Space.xs) {
                Text("More looks").storeText(.name).accessibilityAddTraits(.isHeader)
                ScrollView(.horizontal) {
                    HStack(alignment: .top, spacing: MB.Space.s) {
                        ForEach(more) { (c: GoldCosmetic) in tile(c) }
                    }
                }
                .scrollIndicators(.hidden)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("look-more")
        }
    }

    private func tile(_ c: GoldCosmetic) -> some View {
        let tone: MBRarity = MBRarity(c.rarity)
        return Button { MBHaptics.play(.select); pick(c.id) } label: {
            GeometryReader { (g: GeometryProxy) in
                StorePrizeArt(reward: c.item, width: TryOnStage.relatedArtWidth(c.item.kind, tile: g.size.width), height: 92)
                    .frame(width: g.size.width, height: g.size.height)
            }
            .frame(height: 92)
            .clipped()
            .storeTile(edge: tone.vivid.opacity(0.4), radius: MBStoreTone.tileRadius)
        }
        .buttonStyle(MBPressStyle())
        .containerRelativeFrame(.horizontal, count: 4, span: 1, spacing: MB.Space.s)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(c.item.title + ", " + tone.title)
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("look-more-" + c.id)
    }
}
