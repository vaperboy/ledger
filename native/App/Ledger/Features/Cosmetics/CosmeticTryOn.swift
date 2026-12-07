import SwiftUI
import Simulation

struct TryOnRequest: Identifiable, Equatable {
    var reward: SeasonReward
    var rarity: MBRarity
    var id: String { reward.id }

    init(_ reward: SeasonReward, rarity: MBRarity? = nil) {
        self.reward = reward
        self.rarity = rarity ?? MBRarity(GoldCosmetics.cosmetic(reward.id)?.rarity ?? reward.rarity ?? .common)
    }

    init?(itemID: String) {
        guard let r = SeasonRewards.item(itemID) else { return nil }
        self.init(r)
    }

    static func == (a: TryOnRequest, b: TryOnRequest) -> Bool { a.id == b.id }
}

enum TryOnSurface: String, CaseIterable, Hashable {
    case home = "Home", profile = "Profile", rankings = "Rankings", company = "Company", item = "Item"

    static func list(_ r: SeasonReward) -> [TryOnSurface] {
        switch r.kind {
        case .backdrop: return r.fitsPlayerCard ? [.home, .profile, .rankings] : [.company]
        case .screenBackground: return [.home, .profile]
        case .richListFlair: return [.profile, .rankings]
        case .outfit, .hair, .face, .skin: return [.profile, .rankings]
        case .bankCard: return [.home]
        default: return [.item]
        }
    }
}

extension View {
    func cosmeticTryOn(_ request: Binding<TryOnRequest?>, onShort: @escaping (Int) -> Void = { _ in }) -> some View {
        fullScreenCover(item: request) { (r: TryOnRequest) in
            CosmeticTryOn(request: r, close: { request.wrappedValue = nil }, onShort: { (need: Int) in
                request.wrappedValue = nil
                StorePurchase.afterPopup { onShort(need) }
            })
            .presentationBackground(MB.groundDeep)
        }
    }
}

struct CosmeticTryOn: View {
    let request: TryOnRequest
    var close: () -> Void
    var onShort: (Int) -> Void

    private enum Step: Equatable { case look, confirm, busy, move, failed }

    @Environment(GameStore.self) private var store
    @Environment(OnlineSession.self) private var online
    @ObservedObject private var season = SeasonModel.shared
    @ObservedObject private var local = ProfileLocal.shared
    @State private var surface: TryOnSurface
    @State private var step: Step = .look
    @State private var bought = false

    init(request: TryOnRequest, close: @escaping () -> Void, onShort: @escaping (Int) -> Void) {
        self.request = request
        self.close = close
        self.onShort = onShort
        _surface = State(initialValue: TryOnSurface.list(request.reward).first ?? .item)
    }

    private var r: SeasonReward { request.reward }
    private var surfaces: [TryOnSurface] { TryOnSurface.list(r) }
    private var cosmetic: GoldCosmetic? { GoldCosmetics.cosmetic(r.id) }
    private var price: Int? { cosmetic.flatMap { (c: GoldCosmetic) -> Int? in c.source == .store ? StoreRotation.price(c) : nil } }

    private var owned: Bool {
        if bought || season.pass.owned.contains(r.id) { return true }
        if r.isWearable { return AvatarOwnership().owns(r.id) }
        return MBSkinCatalog.item(r.id)?.source == .free
    }

    private var dressed: AvatarLook { Wearing.look(local.avatar, wearing: r) ?? local.avatar }

    private var worn: Bool {
        if r.isWearable { return local.avatar == dressed }
        if r.kind == .bankCard { return (season.pass.equipped[r.kind.rawValue] ?? MBBankCardSkin.standard.id) == r.id }
        if r.kind == .screenBackground { return (season.pass.equipped[r.kind.rawValue] ?? MBSkinCatalog.defaultBackground.id) == r.id }
        return season.pass.equipped[r.kind.rawValue] == r.id
    }

    private var equippable: Bool { r.isWearable || (r.kind.isEquippable && (r.fitsPlayerCard || r.kind != .backdrop)) }

    var body: some View {
        ZStack(alignment: .top) {
            TryOnBackground(reward: r, surface: surface)
            VStack(spacing: MB.Space.s) {
                topBar
                MBPager(items: surfaces, selection: $surface) { (s: TryOnSurface) in
                    TryOnPage(reward: r, surface: s, look: r.isWearable ? dressed : local.avatar)
                }
                if surfaces.count > 1 {
                    MBSegmented(selection: $surface, items: surfaces, title: { (s: TryOnSurface) -> String in s.rawValue }, style: .tabs, label: "Preview on",
                                identifier: { (s: TryOnSurface) -> String in "tryon-surface-" + s.rawValue.lowercased() })
                        .padding(.horizontal, MB.Space.page)
                }
                panel
            }
        }
        .animation(MBMotion.enter, value: step)
        .animation(MBMotion.enter, value: surface)
        .accessibilityIdentifier("cosmetic-tryon")
    }

    private var topBar: some View {
        HStack(spacing: MB.Space.s) {
            MBRoundButton(icon: .close, label: "Close preview", size: 40) { MBHaptics.play(.close); close() }
                .accessibilityIdentifier("popup-close")
            Spacer(minLength: 0)
            MBStatusPill(text: "Preview", state: .live, overPicture: true)
        }
        .padding(.horizontal, MB.Space.page)
        .padding(.top, MB.Space.s)
    }

    private var panel: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            HStack(spacing: MB.Space.s) {
                Text(r.title).mbText(.cardTitle).lineLimit(1).minimumScaleFactor(0.8)
                RarityTag(rarity: request.rarity)
                Spacer(minLength: 0)
            }
            Text(r.effectLine).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            action.frame(minHeight: 52)
        }
        .padding(MB.Space.l)
        .background {
            RoundedRectangle(cornerRadius: MB.Radius.stage, style: .continuous)
                .fill(MB.groundDeep.opacity(0.92))
                .overlay(RoundedRectangle(cornerRadius: MB.Radius.stage, style: .continuous).strokeBorder(request.rarity.vivid.opacity(0.5), lineWidth: MB.Stroke.hair))
                .ignoresSafeArea(edges: .bottom)
        }
        .padding(.horizontal, MB.Space.s)
    }

    @ViewBuilder private var action: some View {
        switch step {
        case .confirm:
            if let price {
                VStack(alignment: .leading, spacing: MB.Space.s) {
                    Text("\(price) gold leaves your balance of \(StoreSession.shared.gold).").mbText(.caption, color: MB.inkSoft)
                    HStack(spacing: MB.Space.s) {
                        Button("Cancel") { step = .look }.buttonStyle(MBSecondaryButtonStyle(size: .regular)).accessibilityIdentifier("confirm-cancel")
                        Button("Buy · \(price) gold") { buy(price) }.buttonStyle(MBPrimaryButtonStyle(size: .regular)).accessibilityIdentifier("confirm-go")
                    }
                }
            }
        case .busy:
            Text("Buying…").mbText(.caption, color: MB.inkSoft).frame(maxWidth: .infinity)
        case .move:
            VStack(alignment: .leading, spacing: MB.Space.s) {
                Text(r.title + " is worn on another save of your account.").mbText(.caption, color: MB.inkSoft)
                HStack(spacing: MB.Space.s) {
                    Button("Keep it there") { step = .look }.buttonStyle(MBSecondaryButtonStyle(size: .regular))
                    Button("Move it here") { _ = season.equip(r.id, replacing: true); equipped() }.buttonStyle(MBPrimaryButtonStyle(size: .regular))
                }
            }
        case .failed:
            VStack(alignment: .leading, spacing: MB.Space.s) {
                Text("The purchase did not go through. No gold was taken.").mbText(.caption, color: MB.loss)
                Button("Try again") { step = .look }.buttonStyle(MBSecondaryButtonStyle(size: .regular))
            }
        case .look:
            look
        }
    }

    @ViewBuilder private var look: some View {
        if owned {
            if worn {
                HStack(spacing: MB.Space.m) {
                    MBSeal(text: r.isWearable ? "Wearing" : "Equipped").mbSealLand(true)
                    Spacer(minLength: 0)
                    Button("Done") { close() }.buttonStyle(MBSecondaryButtonStyle(size: .regular)).accessibilityIdentifier("tryon-done")
                }
            } else if equippable {
                Button(r.isWearable ? "Wear it" : "Equip") { equip() }
                    .buttonStyle(MBPrimaryButtonStyle(size: .regular))
                    .frame(maxWidth: .infinity)
                    .accessibilityIdentifier("tryon-equip")
            } else {
                MBStatusPill(text: "Owned", state: .ok)
            }
        } else if let price {
            Button("Buy · \(price) gold") { ask(price) }
                .buttonStyle(MBPrimaryButtonStyle(size: .regular))
                .frame(maxWidth: .infinity)
                .accessibilityIdentifier("tryon-buy")
        } else {
            Text(WardrobeSummary.how(r)).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
        }
    }

    private func ask(_ price: Int) {
        let session: StoreSession = StoreSession.shared
        MBHaptics.play(.tick)
        if !session.adminPowers && session.available < price { onShort(price); return }
        step = .confirm
    }

    private func buy(_ price: Int) {
        guard let cosmetic else { return }
        step = .busy
        Task {
            let ok: Bool = await StoreSession.shared.buy(.cosmetic(cosmetic), paidBoxesAllowed: StoreGate.paidBoxesAllowed)
            if ok {
                bought = true
                MBHaptics.play(.rewardRise)
                MBSound.play(.reward)
                step = .look
            } else {
                step = .failed
            }
        }
    }

    private func equip() {
        if r.isWearable {
            local.setAvatar(dressed)
            equipped()
            return
        }
        if case .wornElsewhere = season.equip(r.id) { step = .move; return }
        if r.kind == .backdrop { season.equipProfileCard(nil) }
        equipped()
    }

    private func equipped() {
        step = .look
        MBHaptics.play(.select)
        MBSound.play(.tap)
        LookSync.push(online)
    }
}

private struct TryOnBackground: View {
    var reward: SeasonReward
    var surface: TryOnSurface
    @ObservedObject private var season = SeasonModel.shared

    private var screen: MBSkinItem {
        if reward.kind == .screenBackground { return MBSkinCatalog.background(reward.id) }
        return MBSkinCatalog.background(season.pass.equipped[SeasonReward.Kind.screenBackground.rawValue])
    }

    private var hero: SeasonReward? {
        guard surface == .home else { return nil }
        if reward.kind == .backdrop { return reward }
        return LookKit.item(season.pass.equipped[SeasonReward.Kind.backdrop.rawValue] ?? "")
    }

    var body: some View {
        MBGround(accent: nil, backdropID: surface == .company && reward.kind == .backdrop ? reward.id : "", background: screen, hero: hero)
            .ignoresSafeArea()
    }
}

private struct TryOnPage: View {
    var reward: SeasonReward
    var surface: TryOnSurface
    var look: AvatarLook

    @Environment(GameStore.self) private var store
    @ObservedObject private var season = SeasonModel.shared
    @ObservedObject private var local = ProfileLocal.shared

    private func equipped(_ kind: SeasonReward.Kind) -> SeasonReward? { LookKit.item(season.pass.equipped[kind.rawValue] ?? "") }
    private var backdrop: SeasonReward? { reward.kind == .backdrop ? reward : equipped(.backdrop) }
    private var flair: SeasonReward? { reward.kind == .richListFlair ? reward : equipped(.richListFlair) }
    private var name: String { local.shown(store.engine.map { (e) -> String in PlayerCardData.founderSummary(e, store: store).name } ?? "You") }

    var body: some View {
        ScrollView {
            VStack(spacing: MB.Space.gutter) {
                switch surface {
                case .home: home
                case .profile: profile
                case .rankings: rankings
                case .company: company
                case .item: item
                }
            }
            .padding(.horizontal, MB.Space.page)
            .padding(.vertical, MB.Space.s)
        }
        .scrollIndicators(.hidden)
        .allowsHitTesting(surface == .item ? false : true)
    }

    private var level: Int { store.engine?.playerLevel.level ?? 1 }

    @ViewBuilder private var home: some View {
        MBHeader(home: MBHomeHeaderInfo(name: name, level: level, levelProgress: store.engine?.playerLevel.progress ?? 0, date: "",
                                        gold: StoreSession.shared.gold, look: look, opensProfile: false, showsGold: true))
            .padding(.horizontal, -MB.Space.page)
            .allowsHitTesting(false)
        MBBankCard(summary: GameStore.skinPreviewCard(engine: store.engine), style: .net,
                   skin: MBSkinCatalog.skin(reward.kind == .bankCard ? reward.id : season.pass.equipped[SeasonReward.Kind.bankCard.rawValue]))
            .allowsHitTesting(false)
        ghostCard(height: 132)
        ghostCard(height: 96)
    }

    @ViewBuilder private var profile: some View {
        MBFounderCard(summary: summary, stage: .live, backdrop: backdrop.map { FounderBackdrop.picture($0) } ?? FounderBackdrop(worn: season.pass.equipped),
                      flair: flair, levelProgress: store.engine?.playerLevel.progress ?? 1)
            .allowsHitTesting(false)
        if reward.isWearable {
            ZStack(alignment: .bottom) {
                if let backdrop { BackdropFill(reward: backdrop, scrim: 0.1) } else { RadialGradient(colors: [MB.cardGlow, .clear], center: .bottom, startRadius: 0, endRadius: 320) }
                HalfBodyAvatar(look: look, width: 230)
            }
            .frame(height: 300)
            .clipShape(RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous))
        }
    }

    private var summary: MBFounderCard.Summary {
        var s: MBFounderCard.Summary = store.engine.map { (e) -> MBFounderCard.Summary in PlayerCardData.founderSummary(e, store: store) }
            ?? MBFounderCard.Summary(name: name, look: look, flag: "", country: "", tradeLine: "", founderSince: "", netWorth: nil, currencyCode: nil, level: level, trophies: [])
        s.look = look
        return s
    }

    @ViewBuilder private var rankings: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text("Rich list").mbText(.cardTitle)
            rankRow(rank: 11, name: "Mara Ito", you: false)
            rankRow(rank: 12, name: name, you: true)
            rankRow(rank: 13, name: "Teo Vance", you: false)
        }
        .padding(MB.Space.l)
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
        Text("Other players see this next to your name.").mbText(.caption, color: MB.inkSoft).frame(maxWidth: .infinity, alignment: .leading)
    }

    private func rankRow(rank: Int, name: String, you: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: MB.Radius.control, style: .continuous)
        return HStack(spacing: MB.Space.m) {
            Text("\(rank)").mbText(.rowFigure, color: you ? MB.brassHi : MB.inkSoft).frame(width: 30, alignment: .leading)
            if you {
                ZStack(alignment: .bottom) {
                    if let backdrop { BackdropFill(reward: backdrop, scrim: 0.15) } else { MB.well }
                    AvatarHead(look: look, size: 34)
                }
                .frame(width: 44, height: 44)
                .clipShape(RoundedRectangle(cornerRadius: MB.Radius.control, style: .continuous))
            } else {
                PlayerAvatar(name: name, isYou: false, size: 44)
            }
            Text(name).mbText(.name, color: you ? MB.brassHi : MB.ink).lineLimit(1)
            if you, let flair { FlairMark(reward: flair, size: 24, glows: false) }
            Spacer(minLength: 0)
        }
        .padding(.vertical, MB.Space.s)
        .padding(.horizontal, you ? MB.Space.s : 0)
        .background { if you { shape.fill(MB.selectedTop).overlay(shape.strokeBorder(MB.selectedEdge, lineWidth: MB.Stroke.hair)) } }
    }

    @ViewBuilder private var company: some View {
        Text(store.engine?.state.companies.first(where: { $0.status.isLive })?.name ?? "Your company").mbText(.screenTitle).frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, MB.Space.xxl)
        ghostCard(height: 132)
        ghostCard(height: 96)
    }

    private var item: some View {
        CosmeticScene(reward: reward)
            .aspectRatio(1, contentMode: .fit)
            .clipShape(RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous))
            .mbRarityFrame(MBRarity(reward.rarity ?? .common))
            .padding(.top, MB.Space.xl)
    }

    private func ghostCard(height: CGFloat) -> some View {
        Color.clear.frame(height: height).frame(maxWidth: .infinity).mbCard()
    }
}
