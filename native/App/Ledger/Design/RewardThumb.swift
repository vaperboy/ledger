import SwiftUI
import GameCore
import Businesses
import Simulation

/// Anything a player can be given. Every list, popup and preview draws and describes a reward through this one type,
/// so an outfit, a backdrop or a pile of gold looks the same wherever it is shown.
enum Unlockable {
    /// A pass reward or a cosmetic, with the rarity it is sold or dropped at.
    case reward(SeasonReward, BoxRarity?)
    /// A numbered piece or card the player owns.
    case piece(ArtifactItem)
    case pieceDef(ArtifactDef)
    case card(CardDef)
    case box(BoxKind)
    case gold(Int)
    /// Game money, already written out ("+1 200 kr").
    case cash(String)
    case xp(Int)
    /// A reward known only by its words.
    case other(String)
}

extension Unlockable {
    init(_ r: SeasonReward) { self = .reward(r, GoldCosmetics.cosmetic(r.id)?.rarity ?? r.rarity) }
    init(_ c: GoldCosmetic) { self = .reward(c.item, c.rarity) }

    init?(itemID: String) {
        if let c = GoldCosmetics.cosmetic(itemID) { self.init(c); return }
        guard let r = SeasonRewards.item(itemID) else { return nil }
        self.init(r)
    }

    init(_ r: BoxResult) {
        switch r.content {
        case .cosmetic(let id): self = Unlockable(itemID: id) ?? .other("A cosmetic")
        case .artifact(let item): self = .piece(item)
        case .gold(let g, _): self = .gold(g)
        case .money: self = .cash("Cash prize")
        }
    }

    /// A goal's reward as its words name it: the outfit when the words name one, else the words themselves.
    static func goalReward(_ words: String) -> Unlockable {
        let lead: String = "Outfit: "
        if words.hasPrefix(lead) {
            let name: String = String(words.dropFirst(lead.count))
            if let c = GoldCosmetics.everything.first(where: { (g: GoldCosmetic) -> Bool in g.item.kind == .outfit && g.item.title == name }) { return Unlockable(c) }
        }
        return .other(words)
    }

    private var cardDef: CardDef? {
        switch self {
        case .card(let d): return d
        case .piece(let i): return CardCatalog.def(forItem: i.id)
        case .reward(let r, _): return r.kind == .profileCard || r.kind == .companyCard ? CardCatalog.def(forItem: r.id) : nil
        default: return nil
        }
    }

    /// The card this is, when it is a profile or company card.
    var asCard: CardDef? { cardDef }

    var title: String {
        switch self {
        case .reward(let r, _): return r.title
        case .piece(let i): return CardCatalog.def(forItem: i.id)?.name ?? ArtifactCatalog.def(i.defID)?.name ?? "Artifact"
        case .pieceDef(let d): return d.name
        case .card(let d): return d.name
        case .box(let k): return k.title
        case .gold(let n): return "+" + n.formatted() + " gold"
        case .cash(let text): return text
        case .xp(let n): return "+" + n.formatted() + " XP"
        case .other(let text): return text
        }
    }

    var rarity: BoxRarity? {
        switch self {
        case .reward(_, let r): return r
        case .piece(let i): return CardCatalog.def(forItem: i.id)?.rarity ?? ArtifactCatalog.def(i.defID)?.rarity
        case .pieceDef(let d): return d.rarity
        case .card(let d): return d.rarity
        case .box, .gold, .cash, .xp, .other: return nil
        }
    }

    /// The colour of the frame: the rarity, or the colour of the currency.
    var tint: Color {
        if let r = rarity { return MBRarity(r).color }
        switch self {
        case .gold, .box: return Theme.gold
        case .cash: return Theme.gain
        case .xp: return Color(hex: 0x7F9BC4)
        default: return Theme.inkSoft
        }
    }

    /// What it is and what it does, in one short line.
    var kindLine: String {
        if let d = cardDef {
            return d.kind == .profile ? "Profile card \u{00B7} the look of your player card" : "Company card \u{00B7} the look of one company"
        }
        switch self {
        case .reward(let r, _): return Unlockable.line(r)
        case .piece, .pieceDef: return "Collection piece \u{00B7} shows in your cabinet"
        case .card: return "Card"
        case .box: return "Box \u{00B7} open it in the Store"
        case .gold: return "Gold \u{00B7} spend it in the Store"
        case .cash: return "Cash \u{00B7} paid into your personal account"
        case .xp: return "XP \u{00B7} raises your level and your pass"
        case .other: return "Reward"
        }
    }

    private static func line(_ r: SeasonReward) -> String {
        switch r.kind {
        case .outfit: return "Outfit \u{00B7} wear it on your character"
        case .hair: return "Hair style \u{00B7} wear it on your character"
        case .face: return "Face \u{00B7} for your character"
        case .skin: return "Skin tone \u{00B7} for your character"
        case .backdrop: return r.kindLabel + (r.fitsCompany ? " \u{00B7} behind one of your companies" : " \u{00B7} behind your player card")
        case .richListFlair: return "Flair \u{00B7} next to your name"
        case .namePlate: return "Name plate \u{00B7} styles your name"
        case .tradePlate: return "Trade-name plate \u{00B7} styles your company names"
        case .theme: return "App theme \u{00B7} recolours the app"
        case .badge: return "Badge \u{00B7} shows on your profile"
        case .advisorLine: return "Advisor line \u{00B7} your advisor says it"
        case .saveSlot: return "Save slot \u{00B7} room for one more game"
        case .bankCard: return "Bank card \u{00B7} skins your bank card"
        case .screenBackground: return "Screen background \u{00B7} behind every screen"
        case .box: return "Box \u{00B7} open it in the Store"
        case .gold: return "Gold \u{00B7} spend it in the Store"
        case .xp: return "XP \u{00B7} moves your pass forward"
        case .profileCard: return "Profile card \u{00B7} the look of your player card"
        case .companyCard: return "Company card \u{00B7} the look of one company"
        case .artifact: return "Collection piece \u{00B7} shows in your cabinet"
        }
    }

    /// A longer note for the preview, when the item has one.
    var note: String {
        switch self {
        case .reward(let r, _): return r.detail
        case .piece(let i): return ArtifactCatalog.def(i.defID)?.note ?? ""
        case .pieceDef(let d): return d.note
        default: return ""
        }
    }
}

/// Puts an outfit, a hair style, a face or a skin tone on a look.
enum Wearing {
    private static func key(_ id: String, _ prefix: String) -> String { id.hasPrefix(prefix) ? String(id.dropFirst(prefix.count)) : id }

    /// The look with the item on, or nil when the item is not worn on the character.
    static func look(_ base: AvatarLook, wearing r: SeasonReward) -> AvatarLook? {
        var next: AvatarLook = base
        switch r.kind {
        case .outfit:
            let k: String = key(r.id, "outfit.")
            guard AvatarParts.outfit(k) != nil else { return nil }
            next.outfit = k
        case .hair:
            let k: String = key(r.id, "hair.")
            guard AvatarParts.hair(k) != nil else { return nil }
            next.hair = k
        case .face:
            guard let n = Int(key(r.id, "face.")), AvatarParts.face(n) != nil else { return nil }
            next.face = n
        case .skin:
            let k: String = key(r.id, "skin.")
            guard AvatarParts.skin(k) != nil else { return nil }
            next.skin = k
        default:
            return nil
        }
        return next
    }
}

/// The picture of a reward and nothing else: the item's own art, the player's character wearing it, a card face, a box,
/// or a pile sized to the amount. A plain symbol is drawn only when the item has no art at all.
struct RewardPicture: View {
    var item: Unlockable
    var size: CGFloat
    @ObservedObject private var local = ProfileLocal.shared

    var body: some View {
        content
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }

    @ViewBuilder private var content: some View {
        switch item {
        case .reward(let r, let rarity):
            if r.kind == .box {
                // Pass boxes are opened as free boxes, so they show the free box's chest.
                BoxArt(kind: .free, size: size / 1.1)
            } else if let look = Wearing.look(local.avatar, wearing: r) {
                worn(look, whole: r.kind == .outfit)
            } else if let d = item.asCard {
                CardThumb(def: d, width: size)
            } else {
                pictured(RewardPicture.catalogueSource(ItemArt.category(of: r), r.id), fill: r.kind == .backdrop) {
                    let art: ItemArt = ItemArt(reward: r, rarity: rarity, size: size * 0.8)
                    if art.hasArt { art } else { symbol("gift.fill") }
                }
            }
        case .piece(let i):
            if let d = CardCatalog.def(forItem: i.id) { CardThumb(def: d, width: size) }
            else if let def = ArtifactCatalog.def(i.defID) { piece(def) }
            else { symbol("shippingbox.fill") }
        case .pieceDef(let def):
            piece(def)
        case .card(let d):
            CardThumb(def: d, width: size)
        case .box(let k):
            // The same chest picture as the Store tile and the opening.
            BoxArt(kind: k, size: size / 1.1)
        case .gold(let n):
            pictured(RewardPicture.fileSource("reward.gold.\(RewardPicture.goldTier(n))")) { MBCoin(size: size * 0.62) }
        case .cash:
            pictured(RewardPicture.fileSource("moneypack.handful")) { symbol("banknote.fill") }
        case .xp(let n):
            pictured(RewardPicture.fileSource("reward.xp." + (n >= 250 ? "250" : "200")) ?? RewardPicture.fileSource("icon.xpstar")) { symbol("star.fill") }
        case .other:
            pictured(RewardPicture.fileSource("icon.gift")) { symbol("gift.fill") }
        }
    }

    @ViewBuilder private func piece(_ def: ArtifactDef) -> some View {
        pictured(RewardPicture.catalogueSource(.artifact, def.id)) { ItemArt(artifact: def, size: size * 0.8) }
    }

    /// The player's own character with the item on: the whole half body for an outfit, the head for the rest.
    @ViewBuilder private func worn(_ look: AvatarLook, whole: Bool) -> some View {
        if whole {
            HalfBodyAvatar(look: look, width: size * 0.9).frame(width: size, height: size, alignment: .bottom).clipped()
        } else {
            HalfBodyAvatar(look: look, width: size * 1.6).offset(y: -size * 0.2).frame(width: size, height: size, alignment: .top).clipped()
        }
    }

    private func fitted(_ p: Image) -> some View { p.resizable().scaledToFit().frame(width: size, height: size) }
    private func filled(_ p: Image) -> some View { p.resizable().scaledToFill().frame(width: size, height: size).clipped() }

    private func pictured<Fallback: View>(_ source: ArtSource?, fill: Bool = false, @ViewBuilder fallback: @escaping () -> Fallback) -> some View {
        ArtLoaded(source: source, size: CGSize(width: size, height: size)) { phase in
            switch phase {
            case .image(let p): if fill { filled(p) } else { fitted(p) }
            case .loading: ArtPlaceholder(shape: .rounded(0.22)).frame(width: size, height: size)
            case .missing: fallback()
            }
        }
    }

    private func symbol(_ name: String) -> some View {
        Image(systemName: name).font(.system(size: size * 0.44, weight: .semibold)).foregroundStyle(item.tint)
    }

    static func catalogueSource(_ c: ArtCategory, _ id: String) -> ArtSource? { ArtLibrary.catalogueSource(c, id) }

    static func fileSource(_ name: String) -> ArtSource? { ArtAsset.source(name) }

    /// The pile picture nearest to an amount of gold.
    static func goldTier(_ n: Int) -> Int {
        let tiers: [Int] = [12, 18, 24, 40, 55]
        return tiers.min { (a: Int, b: Int) -> Bool in abs(a - n) < abs(b - n) } ?? 12
    }
}

/// The one thumbnail of a reward: its picture in a frame of its rarity colour. Tapping it opens the preview, unless it sits
/// inside another button.
struct RewardThumb: View {
    var item: Unlockable
    var size: CGFloat = 44
    var opensPreview: Bool = true
    /// Greyed for a reward that is claimed or out of reach.
    var dimmed: Bool = false
    /// Why the reward cannot be used yet (an unclaimed pass tier); the preview then shows this line instead of "Use now".
    var lock: String? = nil
    @Environment(GameStore.self) var store
    @Environment(\.popupClose) private var popupClose

    var body: some View {
        if opensPreview {
            // Inside a popup the preview has no way out to another screen, so it leaves the links off.
            Button { MBHaptics.play(.tick); store.showReward(item, links: popupClose == nil, lock: lock) } label: { tile }
                .buttonStyle(PressableStyle())
                .accessibilityLabel(item.title)
                .accessibilityHint("Shows what it is")
        } else {
            tile.accessibilityHidden(true)
        }
    }

    private var tile: some View {
        let shape = RoundedRectangle(cornerRadius: size * 0.22, style: .continuous)
        let tint: Color = item.tint
        return RewardPicture(item: item, size: size * 0.88)
            .frame(width: size, height: size)
            .background(shape.fill(LinearGradient(colors: [tint.opacity(0.3), Color(hex: 0x15161A)], startPoint: .top, endPoint: .bottom)))
            .clipShape(shape)
            .overlay(shape.strokeBorder(tint.opacity(0.9), lineWidth: max(1, size * 0.035)))
            .saturation(dimmed ? 0.15 : 1)
            .opacity(dimmed ? 0.6 : 1)
    }
}

/// A thumbnail with its amount or name under it, for rows that list what something pays.
struct RewardChip: View {
    var item: Unlockable
    var text: String
    var size: CGFloat = 30
    var dimmed: Bool = false

    var body: some View {
        HStack(spacing: Theme.Space.xs) {
            RewardThumb(item: item, size: size, dimmed: dimmed)
            Text(text).textStyle(.caption, tint: dimmed ? Theme.inkFaint : Theme.ink, numeric: true, weight: .semibold).lineLimit(1).minimumScaleFactor(0.7)
        }
        .accessibilityElement(children: .combine)
    }
}

/// A reward shown big. Things worn on the character are shown on the player's own character, backdrops and profile cards
/// behind it, a company card on a company; everything else is the picture itself.
struct RewardStage: View {
    var item: Unlockable
    var size: CGSize
    var framed: Bool = true
    @Environment(GameStore.self) var store
    @ObservedObject private var local = ProfileLocal.shared
    @ObservedObject private var season = SeasonModel.shared

    private var wornLook: AvatarLook? {
        if case .reward(let r, _) = item { return Wearing.look(local.avatar, wearing: r) }
        return nil
    }

    private var backdrop: SeasonReward? {
        if case .reward(let r, _) = item, r.kind == .backdrop, r.fitsPlayerCard { return r }
        return nil
    }

    /// A company backdrop is previewed on a company, never behind the player.
    private var companyBackdrop: SeasonReward? {
        if case .reward(let r, _) = item, r.kind == .backdrop, r.fitsCompany { return r }
        return nil
    }

    var body: some View {
        let card: CardDef? = item.asCard
        Group {
            if let companyBackdrop {
                CompanyCardView(name: LookKit.company(store).isEmpty ? "Your company" : LookKit.company(store), def: nil, backdrop: companyBackdrop)
                    .frame(width: min(size.width, 300))
            } else if wornLook != nil || backdrop != nil || card?.kind == .profile {
                onPlayer(look: wornLook ?? local.avatar, card: card)
            } else if let card {
                CompanyCardView(name: LookKit.company(store).isEmpty ? "Your company" : LookKit.company(store), def: card)
                    .frame(width: min(size.width, 300))
            } else {
                RewardPicture(item: item, size: min(size.width, size.height) * 0.94)
            }
        }
        .frame(width: size.width, height: size.height)
        .accessibilityHidden(true)
    }

    /// The character in front of the backdrop: the new one when the reward is a backdrop or card, else the one worn now.
    private func onPlayer(look: AvatarLook, card: CardDef?) -> some View {
        let shape = RoundedRectangle(cornerRadius: framed ? Theme.Radius.card : 0, style: .continuous)
        let own: SeasonReward? = card == nil ? LookKit.item(season.pass.equipped[SeasonReward.Kind.backdrop.rawValue] ?? "") : nil
        let behind: SeasonReward? = backdrop ?? own
        let figure: CGFloat = min(size.width * 0.96, size.height * 0.86)
        return ZStack(alignment: .bottom) {
            if let behind { BackdropFill(reward: behind, scrim: 0.12) }
            else if let card { CardFace(def: card, radius: 0) }
            else { LinearGradient(colors: [item.tint.opacity(0.45), Color(hex: 0x1A1B1D)], startPoint: .topLeading, endPoint: .bottomTrailing) }
            HalfBodyAvatar(look: look, width: figure)
        }
        .frame(width: size.width, height: size.height)
        .clipShape(shape)
        .overlay(shape.strokeBorder(item.tint.opacity(framed ? 0.9 : 0), lineWidth: 1.5))
    }
}

/// A screen a reward can be found on afterwards.
enum RewardPlace {
    case cabinet, wardrobe, wallet, bank, pass
}

private struct RewardPlaceOpenerKey: EnvironmentKey { static let defaultValue: ((RewardPlace) -> Void)? = nil }
extension EnvironmentValues {
    /// Set by a screen that opens a reward's place itself (it closes its own popup first); otherwise the store navigates.
    var rewardPlaceOpener: ((RewardPlace) -> Void)? {
        get { self[RewardPlaceOpenerKey.self] }
        set { self[RewardPlaceOpenerKey.self] = newValue }
    }
}

/// One or more rewards shown in the shared popup: a preview of one, or what a claim just gave.
struct RewardReveal: Identifiable {
    let id = UUID()
    var title: String
    var items: [Unlockable]
    /// False when the popup opened over another popup, where a link to another screen would land behind it.
    var links: Bool = true
    /// Set on a preview of a reward the player has not unlocked: it is shown without a way to use it.
    var lock: String? = nil
}

extension GameStore {
    func showReward(_ item: Unlockable, links: Bool = true, lock: String? = nil) {
        let r = RewardReveal(title: "", items: [item], links: links, lock: lock)
        // A preview replaces another preview, but never a claim that is still open.
        if let open = rewardReveal, !open.title.isEmpty { rewardQueue.append(r) } else { rewardReveal = r }
    }

    /// What a claim gave, each with its picture and a way to use it at once.
    func showRewards(_ title: String, _ items: [Unlockable]) {
        guard !items.isEmpty else { return }
        // Claims that land together are shown in one popup; a different title waits its turn.
        if !title.isEmpty {
            if var open = rewardReveal, open.title == title {
                open.items += items
                rewardReveal = open
                return
            }
            if let i = rewardQueue.firstIndex(where: { $0.title == title }) {
                rewardQueue[i].items += items
                return
            }
        }
        let r = RewardReveal(title: title, items: items)
        if rewardReveal == nil { rewardReveal = r } else { rewardQueue.append(r) }
    }

    /// Called when the reward popup closes: shows the next queued reward after the close animation, or lets the calm-moment prompts run.
    func rewardClosed() {
        rewardReveal = nil
        guard !rewardQueue.isEmpty else { requestRatingIfDue(); return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self] in
            guard let self, self.rewardReveal == nil, !self.rewardQueue.isEmpty else { return }
            self.rewardReveal = self.rewardQueue.removeFirst()
        }
    }

    func open(_ place: RewardPlace) {
        switch place {
        case .cabinet: push(.cabinet)
        case .wardrobe: push(.customise)
        case .wallet: openApp(.store)
        case .bank: openApp(.bank)
        case .pass: openSeasonPass()
        }
    }
}

/// What can be done with a reward right now.
enum RewardUse {
    case wear(SeasonReward)
    case character(SeasonReward, AvatarLook)
    case profileCard(ArtifactItem)
    case companyCard(ArtifactItem)
    /// Nothing to put on: where it went, and the screen that shows it.
    case kept(String, RewardPlace?)
    /// Not the player's yet.
    case later(String)

    @MainActor static func of(_ item: Unlockable) -> RewardUse {
        let pass: SeasonPass = SeasonModel.shared.pass
        switch item {
        case .reward(let r, _):
            let mine: Bool = pass.owned.contains(r.id) || AvatarOwnership().owns(r.id)
            switch r.kind {
            case .outfit, .face, .hair, .skin:
                guard mine else { return .later("Yours to wear once you have it.") }
                guard let look = Wearing.look(ProfileLocal.shared.avatar, wearing: r) else { return .kept("In your wardrobe.", .wardrobe) }
                return .character(r, look)
            case .theme, .namePlate, .backdrop, .richListFlair, .tradePlate:
                return mine ? .wear(r) : .later("Yours to use once you have it.")
            case .gold: return .kept("Goes to your gold in the Store.", .wallet)
            case .box: return .kept("Waits in the Store, free to open.", .wallet)
            case .xp: return .kept("Moves your pass forward.", .pass)
            case .profileCard, .companyCard, .artifact, .bankCard, .screenBackground: return .kept("Goes to your cabinet.", .cabinet)
            case .badge: return .kept("Shows on your profile.", nil)
            case .saveSlot: return .kept("Adds room for one more game.", nil)
            case .advisorLine: return .kept("Your advisor uses it from now on.", nil)
            }
        case .piece(let i):
            guard StoreSession.shared.state.cabinet.contains(i.id) else { return .kept("No longer in your cabinet.", nil) }
            if let d = CardCatalog.def(forItem: i.id) { return d.kind == .profile ? .profileCard(i) : .companyCard(i) }
            return .kept("In your cabinet.", .cabinet)
        case .pieceDef, .card: return .kept("Kept in your cabinet once you own it.", .cabinet)
        case .box: return .kept("Waits in the Store.", .wallet)
        case .gold: return .kept("Added to your gold.", .wallet)
        case .cash: return .kept("In your personal account.", .bank)
        case .xp: return .kept("Added to your level.", .pass)
        case .other: return .kept("", nil)
        }
    }
}

/// "Use now" for a reward that can be worn or applied, and where it went with a "Show me" link for one that cannot.
/// It applies the item at once and confirms with a short note over the button.
struct RewardUseBar: View {
    var item: Unlockable
    /// False hides the "Show me" link, for places that say where the reward went themselves.
    var showsPlace: Bool = true
    var links: Bool = true
    /// A reason the reward cannot be used yet; shown in place of every button.
    var lock: String? = nil
    @Environment(GameStore.self) var store
    @Environment(OnlineSession.self) private var online
    @Environment(\.popupClose) private var popupClose
    @Environment(\.rewardPlaceOpener) private var opener
    @ObservedObject private var season = SeasonModel.shared
    @ObservedObject private var local = ProfileLocal.shared
    private let session = StoreSession.shared
    @State private var pending: PendingAction?
    @State private var choosing: Bool = false
    @State private var confirmed: String?

    private var companies: [Company] { store.engine?.state.companies.filter { (c: Company) -> Bool in c.status.isLive } ?? [] }

    var body: some View {
        let use: RewardUse = RewardUse.of(item)
        Group {
            if let lock {
                Text(lock).textStyle(.caption, tint: Theme.inkSoft, weight: .semibold).multilineTextAlignment(.center)
            } else if choosing {
                companyList(use)
            } else {
                switch use {
                case .wear(let r):
                    HStack(spacing: Theme.Space.s) {
                        // A profile backdrop goes on the card only, a company backdrop on a company only.
                        if r.fitsPlayerCard {
                            useButton(inUse: season.pass.equipped[r.kind.rawValue] == r.id) { wear(r) }
                        } else if companies.isEmpty {
                            Text("Start a company to use it.").textStyle(.caption).multilineTextAlignment(.center)
                        } else {
                            useButton(inUse: false) { onCompany(use) }
                        }
                    }
                case .character(let r, let look):
                    useButton(inUse: look == local.avatar) { local.setAvatar(look); finish(r.title + " is on your character.") }
                case .profileCard(let i):
                    useButton(inUse: season.pass.equipped[SeasonPass.profileCardKey] == i.id) { useProfileCard(i) }
                case .companyCard:
                    if companies.isEmpty { Text("Start a company to use it.").textStyle(.caption).multilineTextAlignment(.center) }
                    else { useButton(inUse: false) { onCompany(use) } }
                case .kept(let text, let place):
                    if showsPlace && !text.isEmpty { keptLine(text, place) }
                case .later(let text):
                    Text(text).textStyle(.caption).multilineTextAlignment(.center)
                }
            }
        }
        .frame(maxWidth: .infinity)
        .overlay {
            if let confirmed {
                Text(confirmed).textStyle(.caption, tint: Theme.accentInk, weight: .semibold).lineLimit(1).minimumScaleFactor(0.7)
                    .padding(.horizontal, Theme.Space.m).frame(minHeight: 30)
                    .background(Capsule().fill(Theme.gain))
                    .transition(.opacity.combined(with: .scale(scale: 0.9)))
                    .allowsHitTesting(false)
                    .accessibilityAddTraits(.isStaticText)
            }
        }
        .mbConfirm($pending)
    }

    private func useButton(inUse: Bool, _ action: @escaping () -> Void) -> some View {
        Group {
            if inUse {
                Button {} label: { Text("In use").frame(maxWidth: .infinity) }
                    .buttonStyle(SecondaryButtonStyle(size: .compact, fullWidth: true, passive: true))
                    .disabled(true)
            } else {
                Button { action() } label: { Text("Use now").frame(maxWidth: .infinity) }
                    .buttonStyle(PrimaryButtonStyle(size: .compact, fullWidth: true))
                    .accessibilityIdentifier("reward-use-now")
            }
        }
    }

    private func keptLine(_ text: String, _ place: RewardPlace?) -> some View {
        HStack(spacing: Theme.Space.s) {
            Text(text).textStyle(.caption, tint: Theme.gain).lineLimit(1).minimumScaleFactor(0.7)
            if let place, links {
                Button { show(place) } label: { Text("Show me").textStyle(.caption, tint: Theme.accent, weight: .semibold).frame(minHeight: 30).contentShape(Rectangle()) }
                    .buttonStyle(PressableStyle())
                    .accessibilityIdentifier("reward-show-me")
            }
        }
    }

    private func companyList(_ use: RewardUse) -> some View {
        VStack(spacing: Theme.Space.xs) {
            Text("Which company?").textStyle(.caption)
            ScrollView(.horizontal) {
                HStack(spacing: Theme.Space.s) {
                    ForEach(companies) { (c: Company) in
                        Button { apply(use, to: c) } label: { Text(c.name).lineLimit(1) }
                            .buttonStyle(SecondaryButtonStyle(size: .compact))
                    }
                    Button { choosing = false } label: { Text("Cancel") }
                        .buttonStyle(TertiaryButtonStyle(size: .compact))
                }
            }
            .scrollIndicators(.hidden)
        }
    }

    /// With one company it is applied at once; with several the player picks.
    private func onCompany(_ use: RewardUse) {
        let list: [Company] = companies
        if list.count == 1, let only = list.first { apply(use, to: only) } else { choosing = true }
    }

    private func apply(_ use: RewardUse, to c: Company) {
        choosing = false
        let companyID: Int = c.id
        switch use {
        case .wear(let r):
            let id: String = r.id
            _ = store.act { (e: inout GameEngine) -> Void in _ = e.setCompanyBackdrop(companyID: companyID, id: id) }
            finish(r.title + " is on " + c.name + ".")
        case .companyCard(let i):
            let cabinet: Cabinet = session.state.cabinet
            let id: String = i.id
            _ = store.act { (e: inout GameEngine) -> Void in _ = e.applyCompanyCard(itemID: id, companyID: companyID, cabinet: cabinet) }
            finish(item.title + " is on " + c.name + ".")
        default:
            break
        }
    }

    private func wear(_ r: SeasonReward) {
        let id: String = r.id
        let name: String = r.title
        switch season.equip(id) {
        case .equipped:
            finish(name + " is in use.")
        case .wornElsewhere:
            pending = PendingAction(title: "Replace?", message: name + " is worn on another save of your account. Move it here?", button: "Move", alwaysAsk: true) {
                SeasonModel.shared.equip(id, replacing: true)
                finish(name + " is in use.")
            }
        case .notOwned:
            store.tell("Not yours yet", name + " has not reached your collection.", tone: "warn")
        }
    }

    private func useProfileCard(_ i: ArtifactItem) {
        let id: String = i.id
        let name: String = item.title
        season.unequip(.backdrop)
        switch season.equipProfileCard(id) {
        case .equipped:
            finish(name + " is on your player card.")
        case .wornElsewhere:
            pending = PendingAction(title: "Replace?", message: name + " is worn on another save of your account. Move it here?", button: "Move", alwaysAsk: true) {
                SeasonModel.shared.equipProfileCard(id, replacing: true)
                finish(name + " is on your player card.")
            }
        case .notOwned:
            store.tell("Not yours yet", name + " is not in your cabinet.", tone: "warn")
        }
    }

    /// The look other players see follows, and a short note confirms what changed.
    private func finish(_ text: String) {
        MBHaptics.play(.outcomeGood)
        LookSync.push(online)
        Motion.animate(.easeOut(duration: 0.2)) { confirmed = text }
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 1_800_000_000)
            Motion.animate(.easeIn(duration: 0.25)) { confirmed = nil }
        }
    }

    /// The popup closes first, so the screen is not opened underneath it.
    private func show(_ place: RewardPlace) {
        MBHaptics.play(.tick)
        if let opener { opener(place); return }
        let s: GameStore = store
        popupClose?()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { s.open(place) }
    }
}

/// Name, what it is and what it does, for a reward shown big.
struct RewardFacts: View {
    var item: Unlockable
    /// Shown after the rarity, for example "8 of 100" or "New".
    var extra: String = ""
    /// The rarity a prize was drawn at, for gold and cash that have none of their own.
    var rarity: BoxRarity? = nil

    var body: some View {
        VStack(spacing: Theme.Space.xxs) {
            HStack(spacing: Theme.Space.s) {
                if let r = rarity ?? item.rarity { Text(r.title).mbText(.caption, color: MBRarity(r).color) }
                if !extra.isEmpty { Text(extra).textStyle(.caption, tint: item.tint, numeric: true, weight: .semibold) }
            }
            Text(item.title).textStyle(.title).multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.7)
            Text(item.kindLine).textStyle(.caption, tint: Theme.inkSoft).multilineTextAlignment(.center).lineLimit(1).minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }
}

/// The shared reward popup: one reward shown big with what it is and "Use now", or the rewards of a claim to step through.
struct RewardRevealCard: View {
    var reveal: RewardReveal
    @State private var index: Int = 0

    var body: some View {
        let items: [Unlockable] = reveal.items
        let at: Int = min(max(0, index), max(0, items.count - 1))
        VStack(spacing: Theme.Space.m) {
            if items.count > 1 {
                ScrollView(.horizontal) {
                    HStack(spacing: Theme.Space.s) {
                        ForEach(Array(items.enumerated()), id: \.offset) { (i: Int, it: Unlockable) in
                            Button { MBHaptics.play(.select); index = i } label: {
                                RewardThumb(item: it, size: 48, opensPreview: false)
                                    .overlay(RoundedRectangle(cornerRadius: 48 * 0.22, style: .continuous).strokeBorder(i == at ? Theme.ink : Color.clear, lineWidth: 2))
                            }
                            .buttonStyle(PressableStyle())
                            .accessibilityLabel(it.title)
                            .accessibilityAddTraits(i == at ? .isSelected : [])
                        }
                    }
                    .padding(.horizontal, 2).padding(.vertical, 2)
                }
                .scrollIndicators(.hidden)
            }
            if !items.isEmpty {
                let item: Unlockable = items[at]
                RewardStage(item: item, size: CGSize(width: 236, height: 200))
                    .background(RadialGradient(colors: [item.tint.opacity(0.35), item.tint.opacity(0)], center: .center, startRadius: 4, endRadius: 150).frame(width: 300, height: 300))
                    .id(at)
                RewardFacts(item: item)
                if !item.note.isEmpty {
                    Text(item.note).textStyle(.caption).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                }
                RewardUseBar(item: item, links: reveal.links, lock: reveal.lock).frame(maxWidth: 320).id(at)
            }
        }
        .frame(maxWidth: .infinity)
        .mbSheetTitle(reveal.title.isEmpty ? (items.count == 1 ? "" : "Rewards") : reveal.title)
    }
}

extension View {
    /// The one home of the reward preview and the claim popup.
    func rewardRevealPopup(_ store: GameStore) -> some View {
        mbSheet(item: Binding<RewardReveal?>(get: { store.rewardReveal }, set: { (v: RewardReveal?) -> Void in if v == nil { store.rewardClosed() } else { store.rewardReveal = v } })) { (r: RewardReveal) -> AnyView in
            AnyView(RewardRevealCard(reveal: r).environment(store))
        }
    }
}
