import SwiftUI
import Simulation

struct StoreLookPage: View {
    var id: String

    private enum Step: Equatable { case look, confirm, busy, failed }

    @Environment(GameStore.self) private var store
    @Environment(OnlineSession.self) private var online
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var season = SeasonModel.shared
    @State private var step: Step = .look
    @State private var tryOn: TryOnRequest?
    @State private var shortOfGold = false
    private let session = StoreSession.shared

    var body: some View {
        if let reward = SeasonRewards.item(id) {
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
                    Color.clear.frame(height: r.kind == .bankCard ? 40 : 260)
                    if r.kind == .bankCard { card(r) }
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
        .cosmeticTryOn($tryOn, onShort: { (_: Int) in shortOfGold = true }, onBox: { (kind: BoxKind) in store.push(.box(kind)) })
        .mbSheet(isPresented: $shortOfGold, title: "Not enough gold", detent: .page) {
            ShortOfGoldCard(needed: price(r) ?? 0, what: r.title, onPacks: {
                shortOfGold = false
                StorePurchase.afterPopup { store.openStoreGold() }
            })
        }
        .accessibilityIdentifier("store-look-page")
    }

    static func kindWord(_ r: SeasonReward) -> String {
        switch r.kind {
        case .bankCard: return "Bank card"
        case .screenBackground: return "Backdrop"
        case .backdrop: return r.fitsPlayerCard ? "Profile backdrop" : "Company backdrop"
        default: return "Look"
        }
    }

    static func effect(_ r: SeasonReward) -> String {
        switch r.kind {
        case .bankCard: return "It shows your money at the top of Home."
        case .screenBackground: return "It goes behind all pages except phone apps."
        case .backdrop: return r.fitsPlayerCard ? "It goes behind your profile." : "It goes behind the pages of one company."
        default: return r.effectLine
        }
    }

    private static func ground(_ r: SeasonReward) -> Color {
        guard r.kind == .screenBackground else { return MBStoreTone.navy }
        let tone: LookTone = LookTone.of(r.id)
        return tone.isDark ? tone.ground.color : MBStoreTone.navy
    }

    @ViewBuilder private func painting(_ r: SeasonReward) -> some View {
        if r.kind == .bankCard {
            StoreLookGround(strength: 0.2)
        } else if r.kind == .backdrop && !r.fitsPlayerCard {
            CosmeticScene(reward: r)
        } else {
            BackdropPicture(reward: r, tall: true, moving: false, crop: r.previewCrop)
        }
    }

    private func card(_ r: SeasonReward) -> some View {
        let figures: (balance: String, digits: String) = store.homeCardFigures
        return BankCardFace(cardID: r.id, balance: figures.balance, digits: figures.digits, width: 300, holder: StorePlayer.name)
            .mbDrop(0.5, radius: 16, y: 10)
            .padding(.vertical, MB.Space.l)
    }

    private func owned(_ r: SeasonReward) -> Bool {
        season.owns(r.id) || MBSkinCatalog.item(r.id)?.source == .free
    }

    private func worn(_ r: SeasonReward) -> Bool {
        let equipped: String? = season.pass.equipped[r.kind.rawValue]
        if r.kind == .bankCard { return (equipped ?? MBBankCardSkin.standard.id) == r.id }
        if r.kind == .screenBackground { return (equipped ?? MBSkinCatalog.defaultBackground.id) == r.id }
        return equipped == r.id
    }

    private func price(_ r: SeasonReward) -> Int? {
        GoldCosmetics.cosmetic(r.id).flatMap { (c: GoldCosmetic) -> Int? in c.source == .store ? StoreRotation.price(c) : nil }
    }

    private func eventBox(_ r: SeasonReward) -> BoxKind? { session.eventBoxes.first { $0.items.contains(r.id) }?.kind }

    private func equippable(_ r: SeasonReward) -> Bool { r.kind.isEquippable && (r.fitsPlayerCard || r.kind != .backdrop) }

    private func headline(_ r: SeasonReward) -> (title: String, line: String) {
        if owned(r) {
            var line: String = Self.effect(r)
            if r.kind == .bankCard && !worn(r) {
                let used: String = MBSkinCatalog.skin(season.pass.equipped[r.kind.rawValue]).title
                line += " Now you use " + used + "."
            }
            return (worn(r) ? "You use " + r.title + " now" : r.title + " is yours", line)
        }
        if let cost = price(r) { return (r.title + " costs " + StoreText.gold(cost), "You have " + StoreText.gold(session.gold) + ".") }
        if eventBox(r) != nil, let set = EventBoxes.currentSet() { return ("Won in " + set.title + " boxes", Self.effect(r)) }
        return (WardrobeSummary.how(r), Self.effect(r))
    }

    private func panel(_ r: SeasonReward) -> some View {
        let words: (title: String, line: String) = headline(r)
        let places: [String] = TryOnSurface.list(r).filter { $0 != .item }.map { $0 == .company ? "a company page" : $0.rawValue }
        return VStack(spacing: MB.Space.s) {
            StoreHeadline(title: words.title, line: words.line)
            action(r)
            if !places.isEmpty {
                row("See it on", places.formatted(.list(type: .and)), identifier: "look-see-on") { tryOn = TryOnRequest(r) }
            }
            row("More looks", "", identifier: "look-more") { dismiss() }
            if owned(r) { LookSellLink(look: r.id, close: { dismiss() }) }
        }
    }

    private func row(_ title: String, _ trailing: String, identifier: String, action: @escaping () -> Void) -> some View {
        StoreRowLink(title: title, trailing: trailing, identifier: identifier, action: action)
    }

    @ViewBuilder private func action(_ r: SeasonReward) -> some View {
        if owned(r) {
            if !worn(r) && equippable(r) {
                gold(TryOnStage.useTitle(r), identifier: "look-use") { use(r) }
            }
        } else if let cost = price(r) {
            switch step {
            case .look:
                if !session.adminPowers && session.available < cost {
                    gold("Get " + StoreText.gold(cost - session.available) + " more", identifier: "look-short") { shortOfGold = true }
                } else {
                    gold("Buy for " + StoreText.gold(cost), identifier: "look-buy") { step = .confirm }
                }
            case .confirm:
                gold("Yes, buy for " + StoreText.gold(cost), identifier: "look-confirm") { buy(r) }
                Button("Cancel") { step = .look }
                    .buttonStyle(MBStoreQuietButtonStyle(wide: true))
                    .accessibilityIdentifier("look-cancel")
            case .busy:
                gold("Buying", identifier: "look-buying") {}.disabled(true)
            case .failed:
                Text("It did not work. No gold was taken.").storeText(.note, MBStoreTone.urgent)
                gold("Try again", identifier: "look-again") { step = .look }
            }
        } else if let kind = eventBox(r) {
            gold("See the box", identifier: "look-box") { store.push(.box(kind)) }
        }
    }

    private func gold(_ title: String, identifier: String, action: @escaping () -> Void) -> some View {
        Button(title) { MBHaptics.play(.tick); action() }
            .buttonStyle(MBStoreGoldButtonStyle(wide: true))
            .accessibilityIdentifier(identifier)
    }

    private func use(_ r: SeasonReward) {
        _ = season.equip(r.id)
        if r.kind == .backdrop { season.equipProfileCard(nil) }
        MBHaptics.play(.select)
        MBSound.play(.tap)
        LookSync.push(online)
    }

    private func buy(_ r: SeasonReward) {
        guard let cosmetic = GoldCosmetics.cosmetic(r.id) else { return }
        step = .busy
        Task {
            let ok: Bool = await session.buy(.cosmetic(cosmetic), paidBoxesAllowed: StoreGate.paidBoxesAllowed)
            if ok {
                MBHaptics.play(.rewardRise)
                MBSound.play(.reward)
                step = .look
            } else {
                step = .failed
            }
        }
    }
}
