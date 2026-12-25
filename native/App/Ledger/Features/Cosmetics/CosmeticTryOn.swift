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

    func title(for r: SeasonReward) -> String {
        switch self {
        case .item: return r.isWearable ? "Try on" : "Close up"
        case .home: return "On Home"
        case .profile: return "On Profile"
        case .rankings: return "In Rankings"
        case .company: return "On company"
        }
    }

    static func list(_ r: SeasonReward) -> [TryOnSurface] {
        [.item] + places(r)
    }

    private static func places(_ r: SeasonReward) -> [TryOnSurface] {
        switch r.kind {
        case .backdrop: return r.fitsPlayerCard ? [.home, .profile, .rankings] : [.company]
        case .screenBackground: return [.home, .profile]
        case .richListFlair: return [.profile, .rankings]
        case .outfit, .hair, .face, .skin: return [.profile, .rankings]
        case .bankCard: return [.home]
        default: return []
        }
    }
}

enum TryOnStage {
    static func hasRays(_ kind: SeasonReward.Kind, _ rarity: MBRarity) -> Bool {
        rarity >= .rare && kind != .backdrop && kind != .screenBackground
    }

    static func sceneRatio(_ kind: SeasonReward.Kind) -> CGFloat { kind == .screenBackground ? 9.0 / 16.0 : 1 }

    static func relatedArtWidth(_ kind: SeasonReward.Kind, tile: CGFloat) -> CGFloat {
        kind == .bankCard ? max(0, min(68, tile - 10)) : 82
    }

    static func useTitle(_ r: SeasonReward) -> String {
        if r.isWearable { return "Wear it" }
        return "Use it"
    }

    static func wornTitle(_ r: SeasonReward) -> String { r.isWearable ? "Wearing" : "In use" }

    static func rarityLine(_ kind: SeasonReward.Kind, _ rarity: MBRarity) -> String {
        switch kind {
        case .bankCard: return rarity.title + " card"
        case .screenBackground: return rarity.title + " background"
        case .backdrop: return rarity.title + " backdrop"
        case .richListFlair: return rarity.title + " emblem"
        default: return rarity.title + " look"
        }
    }

    static func boxLine(_ itemID: String, kind: BoxKind, day: Int? = nil) -> String? {
        guard let odds = EventBoxes.odds(of: itemID, in: kind, day: day), let tier = kind.eventTier else { return nil }
        let chance: String = odds.percent == odds.percent.rounded() ? String(Int(odds.percent)) : String(format: "%.1f", odds.percent)
        let article: String = odds.rarity == .epic ? "an" : "a"
        return "\(tier.title) box, \(kind.price) gold: \(chance) in 100 win \(article) \(odds.rarity.title), one of \(odds.among)"
    }

    static var pickerPalette: MBPalette {
        var look = PlayerLook(tone: LookTone.fallback)
        look.ink = MBStoreTone.ink
        look.soft = MBStoreTone.soft
        look.tile = MBStoreTone.shelf
        look.solid = MBStoreTone.navy
        look.line = MBStoreTone.well
        look.accent = MBStoreTone.gold
        return MBPalette.dressed(look)
    }
}

extension View {
    func cosmeticTryOn(_ request: Binding<TryOnRequest?>, onShort: @escaping (Int) -> Void = { _ in }, onBox: ((BoxKind) -> Void)? = nil) -> some View {
        fullScreenCover(item: request) { (r: TryOnRequest) in
            CosmeticTryOn(request: r, close: { request.wrappedValue = nil }, onShort: { (need: Int) in
                request.wrappedValue = nil
                StorePurchase.afterPopup { onShort(need) }
            }, onBox: onBox.map { (go: @escaping (BoxKind) -> Void) -> (BoxKind) -> Void in
                { (kind: BoxKind) in
                    request.wrappedValue = nil
                    StorePurchase.afterPopup { go(kind) }
                }
            })
            .presentationBackground(MBStoreTone.navy)
        }
    }
}

struct CosmeticTryOn: View {
    var close: () -> Void
    var onShort: (Int) -> Void
    var onBox: ((BoxKind) -> Void)?

    private enum Step: Equatable { case look, confirm, busy, failed }

    @Environment(GameStore.self) private var store
    @Environment(OnlineSession.self) private var online
    @ObservedObject private var season = SeasonModel.shared
    @ObservedObject private var local = ProfileLocal.shared
    @State private var request: TryOnRequest
    @State private var surface: TryOnSurface = .item
    @State private var step: Step = .look
    @State private var bought = false

    init(request: TryOnRequest, close: @escaping () -> Void, onShort: @escaping (Int) -> Void, onBox: ((BoxKind) -> Void)? = nil) {
        self.close = close
        self.onShort = onShort
        self.onBox = onBox
        _request = State(initialValue: request)
    }

    private var r: SeasonReward { request.reward }
    private var surfaces: [TryOnSurface] { TryOnSurface.list(r) }
    private var cosmetic: GoldCosmetic? { GoldCosmetics.cosmetic(r.id) }
    private var price: Int? { cosmetic.flatMap { (c: GoldCosmetic) -> Int? in c.source == .store ? StoreRotation.price(c) : nil } }

    private var owned: Bool {
        if bought || season.owns(r.id) { return true }
        if r.isWearable { return AvatarOwnership().owns(r.id) }
        return MBSkinCatalog.item(r.id)?.source == .free
    }

    private var dressed: AvatarLook { Wearing.look(local.avatar, wearing: r) ?? local.avatar }

    private var eventKind: BoxKind? { StoreSession.shared.eventBoxes.last { $0.items.contains(r.id) }?.kind }

    private var related: [GoldCosmetic] {
        let ids: [String] = StoreSession.shared.eventBoxes.last?.items ?? []
        let inEvent: Bool = ids.contains(r.id)
        let pool: [GoldCosmetic] = inEvent
            ? ids.compactMap { (id: String) -> GoldCosmetic? in GoldCosmetics.cosmetic(id) }
            : GoldCosmetics.everything.filter { $0.source == .store && $0.item.kind == r.kind }
        let others: [GoldCosmetic] = pool.filter { $0.id != r.id }
        return Array(others.prefix(8))
    }

    private func show(_ c: GoldCosmetic) {
        MBHaptics.play(.select)
        request = TryOnRequest(c.item, rarity: MBRarity(c.rarity))
        step = .look
        bought = false
        if !TryOnSurface.list(c.item).contains(surface) { surface = .item }
    }

    private var worn: Bool {
        if r.isWearable { return local.avatar == dressed }
        if r.kind == .bankCard { return (season.pass.equipped[r.kind.rawValue] ?? MBBankCardSkin.standard.id) == r.id }
        if r.kind == .screenBackground { return (season.pass.equipped[r.kind.rawValue] ?? MBSkinCatalog.defaultBackground.id) == r.id }
        return season.pass.equipped[r.kind.rawValue] == r.id
    }

    private var equippable: Bool { r.isWearable || (r.kind.isEquippable && (r.fitsPlayerCard || r.kind != .backdrop)) }

    var body: some View {
        ZStack(alignment: .top) {
            TryOnBackground(reward: r, rarity: request.rarity, surface: surface)
            VStack(spacing: MB.Space.s) {
                topBar
                MBPager(items: surfaces, selection: $surface) { (s: TryOnSurface) in
                    TryOnPage(reward: r, rarity: request.rarity, surface: s, look: r.isWearable ? dressed : local.avatar)
                }
                if surfaces.count > 1 { surfacePicker }
                panel
            }
        }
        .animation(MBMotion.enter, value: step)
        .animation(MBMotion.enter, value: surface)
        .accessibilityIdentifier("cosmetic-tryon")
    }

    private var surfacePicker: some View {
        MBSegmented(selection: $surface, items: surfaces, title: { (s: TryOnSurface) -> String in s.title(for: r) }, style: .tabs, label: "Preview on",
                    identifier: { (s: TryOnSurface) -> String in "tryon-surface-" + s.rawValue.lowercased() })
            .environment(\.mbPalette, TryOnStage.pickerPalette)
            .padding(.horizontal, MB.Space.page)
    }

    private var topBar: some View {
        HStack(spacing: MB.Space.s) {
            MBRoundButton(icon: .back, label: "Close preview", size: 44) { MBHaptics.play(.close); close() }
                .accessibilityIdentifier("popup-close")
            Spacer(minLength: 0)
        }
        .padding(.horizontal, MB.Space.page)
        .padding(.top, MB.Space.s)
    }

    private var panel: some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            headline
            if owned { LookSellLink(look: r.id, close: close) }
            if !related.isEmpty { relatedRow }
        }
        .padding(.horizontal, MBStoreTone.side)
        .padding(.top, MB.Space.page)
        .padding(.bottom, MB.Space.s)
        .frame(maxWidth: .infinity)
        .background {
            UnevenRoundedRectangle(topLeadingRadius: MBStoreTone.sheetRadius, topTrailingRadius: MBStoreTone.sheetRadius, style: .continuous)
                .fill(MBStoreTone.navy)
                .ignoresSafeArea(edges: .bottom)
        }
    }

    private var oneButton: Bool {
        guard step == .look else { return false }
        if owned { return !worn && equippable }
        return price != nil || (eventKind != nil && onBox != nil)
    }

    @ViewBuilder private var headline: some View {
        if oneButton {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: MB.Space.l) {
                    names.frame(idealWidth: 140, maxWidth: .infinity, alignment: .leading)
                    button(wide: false).fixedSize(horizontal: true, vertical: false)
                }
                VStack(alignment: .leading, spacing: MB.Space.s) {
                    names
                    button(wide: true)
                }
            }
        } else {
            VStack(alignment: .leading, spacing: MB.Space.s) {
                names
                action.frame(minHeight: MB.Space.touch)
            }
        }
    }

    private var names: some View {
        VStack(alignment: .leading, spacing: MB.Space.xxs) {
            Text(r.title).storeText(.section).lineLimit(2).minimumScaleFactor(0.8).fixedSize(horizontal: false, vertical: true)
            Text(sourceLine).storeText(.note, MBStoreTone.soft).fixedSize(horizontal: false, vertical: true)
            if !r.effectLine.isEmpty { Text(r.effectLine).storeText(.note, MBStoreTone.faint).fixedSize(horizontal: false, vertical: true) }
        }
    }

    private var sourceLine: String {
        let line: String = TryOnStage.rarityLine(r.kind, request.rarity)
        guard let set = EventBoxes.currentSet(), set.items.contains(r.id) else { return line }
        return line + ", from " + set.title + " boxes"
    }

    @ViewBuilder private func button(wide: Bool) -> some View {
        if owned {
            Button(TryOnStage.useTitle(r)) { equip() }
                .buttonStyle(MBStoreGoldButtonStyle(wide: wide))
                .accessibilityIdentifier("tryon-equip")
        } else if let price {
            Button { ask(price) } label: { StoreCoinLabel(lead: "Buy,", amount: price) }
                .buttonStyle(MBStoreGoldButtonStyle(wide: wide))
                .accessibilityLabel("Buy for " + StoreText.gold(price))
                .accessibilityIdentifier("tryon-buy")
        } else if let kind = eventKind, let onBox {
            Button("See the box") { MBHaptics.play(.tick); onBox(kind) }
                .buttonStyle(MBStoreGoldButtonStyle(wide: wide))
                .accessibilityIdentifier("tryon-box")
        }
    }

    private var relatedRow: some View {
        ScrollView(.horizontal) {
            HStack(spacing: MB.Space.m) {
                relatedTile(r, rarity: request.rarity, selected: true) {}
                ForEach(related) { (c: GoldCosmetic) in
                    relatedTile(c.item, rarity: MBRarity(c.rarity), selected: false) { show(c) }
                }
            }
            .padding(.vertical, MB.Space.xs)
        }
        .contentMargins(.horizontal, MB.Space.xxs, for: .scrollContent)
        .scrollIndicators(.hidden)
    }

    private func relatedTile(_ reward: SeasonReward, rarity: MBRarity, selected: Bool, action: @escaping () -> Void) -> some View {
        let shape = RoundedRectangle(cornerRadius: MBStoreTone.tileRadius, style: .continuous)
        return Button(action: action) {
            MBStoreTone.well
                .frame(height: 92)
                .overlay(alignment: .top) {
                    GeometryReader { (g: GeometryProxy) in
                        StorePrizeArt(reward: reward, width: TryOnStage.relatedArtWidth(reward.kind, tile: g.size.width), height: 92)
                            .frame(width: g.size.width, alignment: .top)
                    }
                }
                .clipShape(shape)
                .overlay(shape.strokeBorder(selected ? MBStoreTone.gold : rarity.vivid.opacity(0.4), lineWidth: selected ? 3 : 1))
        }
        .buttonStyle(MBPressStyle())
        .containerRelativeFrame(.horizontal, count: 4, span: 1, spacing: MB.Space.m)
        .accessibilityLabel(reward.title + ", " + rarity.title)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier("tryon-related-" + reward.id)
    }

    @ViewBuilder private var action: some View {
        switch step {
        case .confirm:
            if let price {
                VStack(alignment: .leading, spacing: MB.Space.s) {
                    Text("\(price) gold leaves your balance of \(StoreSession.shared.gold).").storeText(.note, MBStoreTone.soft)
                    HStack(spacing: MB.Space.s) {
                        Button("Cancel") { step = .look }.buttonStyle(MBStoreQuietButtonStyle(wide: true)).accessibilityIdentifier("confirm-cancel")
                        Button { buy(price) } label: { StoreCoinLabel(lead: "Buy for", amount: price) }.buttonStyle(MBStoreGoldButtonStyle(wide: true)).accessibilityIdentifier("confirm-go")
                    }
                }
            }
        case .busy:
            Text("Buying…").storeText(.note, MBStoreTone.soft).frame(maxWidth: .infinity)
        case .failed:
            VStack(alignment: .leading, spacing: MB.Space.s) {
                Text("The purchase did not go through. No gold was taken.").storeText(.note, MBStoreTone.urgent)
                Button("Try again") { step = .look }.buttonStyle(MBStoreQuietButtonStyle())
            }
        case .look:
            look
        }
    }

    @ViewBuilder private var look: some View {
        if owned {
            if worn {
                HStack(spacing: MB.Space.m) {
                    MBSeal(text: TryOnStage.wornTitle(r)).mbSealLand(true)
                    Spacer(minLength: 0)
                    Button("Done") { close() }.buttonStyle(MBStoreQuietButtonStyle()).accessibilityIdentifier("tryon-done")
                }
            } else {
                MBStatusPill(text: "Owned", state: .ok)
            }
        } else {
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                Text(WardrobeSummary.how(r)).storeText(.body, MBStoreTone.gold)
                    .fixedSize(horizontal: false, vertical: true)
                if let chance = eventKind.flatMap({ (k: BoxKind) -> String? in TryOnStage.boxLine(r.id, kind: k) }) {
                    Text(chance).storeText(.note, MBStoreTone.soft).fixedSize(horizontal: false, vertical: true)
                }
            }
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
        _ = season.equip(r.id)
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
    var rarity: MBRarity
    var surface: TryOnSurface
    @ObservedObject private var season = SeasonModel.shared

    private var event: EventSet? { TryOnEvent.set(reward) }

    private var hall: SeasonReward? {
        event?.items.compactMap { (id: String) -> GoldCosmetic? in GoldCosmetics.cosmetic(id) }
            .first { (c: GoldCosmetic) -> Bool in c.item.kind == .backdrop && c.id != reward.id }?.item
    }

    private var picture: SeasonReward? {
        if let hall { return hall }
        let own: SeasonReward? = LookKit.item(season.pass.equipped[SeasonReward.Kind.backdrop.rawValue] ?? "")
        return own?.id == reward.id ? nil : own
    }

    private var stage: some View {
        ZStack {
            MBStoreTone.navy
            if let picture {
                BackdropPicture(reward: picture, tall: true, moving: false, crop: picture.previewCrop)
            } else {
                MBGround(background: screen)
            }
            LinearGradient(colors: [MBStoreTone.navy.opacity(0.4), MBStoreTone.navy.opacity(0.1), MBStoreTone.navy.opacity(0.1), MBStoreTone.navy],
                           startPoint: .top, endPoint: .bottom)
            if TryOnStage.hasRays(reward.kind, rarity) {
                RadialGradient(colors: [TryOnEvent.tone(reward, rarity).opacity(0.4), .clear], center: UnitPoint(x: 0.5, y: 0.35), startRadius: 0, endRadius: 320)
            }
        }
    }

    private var screen: MBSkinItem {
        if reward.kind == .screenBackground { return MBSkinCatalog.background(reward.id) }
        return MBSkinCatalog.background(season.pass.equipped[SeasonReward.Kind.screenBackground.rawValue])
    }

    var body: some View {
        Group {
            if surface == .home {
                EquippedBackground(trial: reward)
            } else if surface == .item {
                stage
            } else {
                MBGround(background: screen)
            }
        }
        .environment(\.mbPalette, .game)
        .ignoresSafeArea()
    }
}

@MainActor
private enum TryOnEvent {
    static func set(_ reward: SeasonReward) -> EventSet? {
        EventBoxes.currentSet().flatMap { (set: EventSet) -> EventSet? in set.items.contains(reward.id) ? set : nil }
    }

    static func tone(_ reward: SeasonReward, _ rarity: MBRarity) -> Color {
        if let colour = set(reward)?.colors.first { return MB.swatch(colour) }
        return rarity.vivid
    }
}

private struct TryOnPage: View {
    var reward: SeasonReward
    var rarity: MBRarity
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
        if surface == .item {
            item
                .padding(.horizontal, MB.Space.page)
                .allowsHitTesting(false)
        } else {
            places
        }
    }

    private var places: some View {
        ScrollView {
            VStack(spacing: MB.Space.gutter) {
                switch surface {
                case .home: home
                case .profile: profile
                case .rankings: rankings
                case .company: company
                case .item: EmptyView()
                }
            }
            .padding(.horizontal, MB.Space.page)
            .padding(.vertical, MB.Space.s)
        }
        .scrollIndicators(.hidden)
    }

    private var level: Int { store.engine?.playerLevel.level ?? 1 }

    private var homeBackground: String {
        reward.kind == .screenBackground ? reward.id : PlayerLook.equippedBackgroundID()
    }

    private var homeCard: String {
        MBSkinCatalog.skin(reward.kind == .bankCard ? reward.id : season.pass.equipped[SeasonReward.Kind.bankCard.rawValue]).id
    }

    @ViewBuilder private var home: some View {
        HomeTopBar(header: HomeHeaderSummary(name: name, level: level, levelProgress: store.engine?.playerLevel.progress ?? 0, dateText: "Today", avatar: nil),
                   waiting: 0, openBell: {})
            .background(LookBackdrop(backgroundID: homeBackground))
            .padding(.horizontal, -MB.Space.page)
            .allowsHitTesting(false)
        homeWorthCard
            .allowsHitTesting(false)
        LookMiniPanel(backgroundID: homeBackground, height: 228)
    }

    private var homeCardSummary: MBGlossCardSummary {
        store.memo("tryon.homeCard") { (e: GameEngine) -> MBGlossCardSummary in HomeSummary.make(e, cards: [], seasonReady: 0).card }
            ?? HomeSummary.placeholder.card
    }

    private var homeWorthCard: some View {
        let summary: MBGlossCardSummary = homeCardSummary
        return ViewThatFits(in: .horizontal) {
            worthCard(summary, width: 408)
            worthCard(summary, width: 370)
            worthCard(summary, width: 343)
            worthCard(summary, width: 288)
        }
    }

    private func worthCard(_ summary: MBGlossCardSummary, width: CGFloat) -> WorthCard {
        WorthCard(cardID: homeCard, summary: summary, width: width, openRecords: {}, openBank: {})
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
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
        Text("Other players see this next to your name.").mbText(.caption, color: MB.inkSoft).frame(maxWidth: .infinity, alignment: .leading)
    }

    private func rankRow(rank: Int, name: String, you: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: MB.Radius.control, style: .continuous)
        return HStack(spacing: MB.Space.m) {
            Text("\(rank)").mbText(.rowFigure, color: you ? MB.brassHi : MB.inkSoft).frame(minWidth: 30, alignment: .leading)
            if you {
                ZStack(alignment: .bottom) {
                    if let backdrop { BackdropFill(reward: backdrop, scrim: 0.15) } else { MB.well }
                    AvatarHead(look: look, size: 34)
                }
                .frame(width: 44, height: 44)
                .clipShape(RoundedRectangle(cornerRadius: MB.Radius.control, style: .continuous))
            } else {
                PlayerFace(identity: PlayerIdentity(id: name, name: name, isYou: false), size: 44)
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

    @ViewBuilder private var item: some View {
        if reward.isWearable {
            GeometryReader { (g: GeometryProxy) in
                HalfBodyAvatar(look: look, width: max(120, min(380, g.size.width, g.size.height / AvatarArt.aspect)))
                    .mbGlow(MBStoreTone.ink.opacity(0.35), radius: 20)
                    .background { rays }
                    .frame(width: g.size.width, height: g.size.height, alignment: .bottom)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Your character wearing " + reward.title)
        } else if reward.kind == .bankCard {
            fittingCard(reward.id, balance: figures.balance, digits: figures.digits)
                .background { rays }
                .frame(maxHeight: .infinity)
                .accessibilityLabel(reward.title + " bank card")
        } else {
            CosmeticScene(reward: reward)
                .aspectRatio(TryOnStage.sceneRatio(reward.kind), contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous))
                .mbRarityFrame(MBRarity(reward.rarity ?? .common))
                .background { rays }
                .frame(maxHeight: .infinity)
        }
    }

    @ViewBuilder private var rays: some View {
        if TryOnStage.hasRays(reward.kind, rarity) { MBStoreRays(color: TryOnEvent.tone(reward, rarity), size: 520, strength: 0.4) }
    }

    private var figures: (balance: String, digits: String) { store.homeCardFigures }

    private func fittingCard(_ id: String, balance: String, digits: String) -> some View {
        ViewThatFits(in: .horizontal) {
            BankCardFace(cardID: id, balance: balance, digits: digits, width: 320)
            BankCardFace(cardID: id, balance: balance, digits: digits, width: 288)
            BankCardFace(cardID: id, balance: balance, digits: digits, width: 256)
        }
    }

    private func ghostCard(height: CGFloat) -> some View {
        Color.clear.frame(height: height).frame(maxWidth: .infinity).mbCard()
    }
}
