import SwiftUI
import GameCore
import Businesses
import Simulation

enum Unlockable {
    case reward(SeasonReward, BoxRarity?)
    case piece(ArtifactItem)
    case pieceDef(ArtifactDef)
    case card(CardDef)
    case box(BoxKind)
    case gold(Int)
    case cash(String)
    case xp(Int)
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

    var asCard: CardDef? { cardDef }

    var title: String {
        switch self {
        case .reward(let r, _): return r.title
        case .piece(let i): return CardCatalog.def(forItem: i.id)?.name ?? ArtifactCatalog.def(i.defID)?.name ?? "Artifact"
        case .pieceDef(let d): return d.name
        case .card(let d): return d.name
        case .box(let k): return k.title
        case .gold(let n): return "+" + n.whole + " gold"
        case .cash(let text): return text
        case .xp(let n): return "+" + n.whole + " XP"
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

    var tint: Color {
        if let r = rarity { return MBRarity(r).color }
        switch self {
        case .gold, .box: return MB.brass
        case .cash: return MB.gain
        case .xp: return Color(hex: 0x7F9BC4)
        default: return MB.inkSoft
        }
    }

    var kindLine: String {
        if let d = cardDef {
            return d.kind == .profile ? "Profile card \u{00B7} the look of your player card" : "Company card \u{00B7} the look of one company"
        }
        switch self {
        case .reward(let r, _): return Unlockable.line(r)
        case .piece, .pieceDef: return "Collection piece \u{00B7} shows under Cards and collectibles"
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
        case .bankCard: return "Bank card \u{00B7} skins your bank card"
        case .screenBackground: return "Screen background \u{00B7} Home and your game pages"
        case .buildingStyle: return "Building style \u{00B7} a roof for one of your companies"
        case .box: return "Box \u{00B7} open it in the Store"
        case .gold: return "Gold \u{00B7} spend it in the Store"
        case .xp: return "XP \u{00B7} moves your pass forward"
        case .profileCard: return "Profile card \u{00B7} the look of your player card"
        case .companyCard: return "Company card \u{00B7} the look of one company"
        case .artifact: return "Collection piece \u{00B7} shows under Cards and collectibles"
        }
    }

    var note: String {
        switch self {
        case .reward(let r, _): return r.detail
        case .piece(let i): return ArtifactCatalog.def(i.defID)?.note ?? ""
        case .pieceDef(let d): return d.note
        default: return ""
        }
    }
}

enum Wearing {
    private static func key(_ id: String, _ prefix: String) -> String { id.hasPrefix(prefix) ? String(id.dropFirst(prefix.count)) : id }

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

struct RewardPicture: View {
    var item: Unlockable
    var size: CGFloat
    @State private var look: AvatarLook = ProfileLocal.shared.avatar

    var body: some View {
        content
            .frame(width: size, height: size)
            .onAppear { look = ProfileLocal.shared.avatar }
            .accessibilityHidden(true)
    }

    @ViewBuilder private var content: some View {
        switch item {
        case .reward(let r, let rarity):
            if r.kind == .box {
                BoxArt(kind: .free, size: size / 1.1)
            } else if let dressed = Wearing.look(look, wearing: r) {
                worn(dressed, whole: r.kind == .outfit)
            } else if let d = item.asCard {
                CardThumb(def: d, width: size)
            } else {
                pictured(RewardPicture.catalogueSource(ItemArt.category(of: r), r.id), fill: r.kind == .backdrop || r.kind == .screenBackground,
                         tall: r.kind == .screenBackground) {
                    let art: ItemArt = ItemArt(reward: r, rarity: rarity, size: size * 0.8)
                    if art.hasArt { art } else { symbol(.gift) }
                }
            }
        case .piece(let i):
            if let d = CardCatalog.def(forItem: i.id) { CardThumb(def: d, width: size) }
            else if let def = ArtifactCatalog.def(i.defID) { piece(def) }
            else { symbol(.gift) }
        case .pieceDef(let def):
            piece(def)
        case .card(let d):
            CardThumb(def: d, width: size)
        case .box(let k):
            BoxArt(kind: k, size: size / 1.1)
        case .gold(let n):
            pictured(RewardPicture.fileSource("reward.gold.\(RewardPicture.goldTier(n))")) { MBCoin(size: size * 0.62) }
        case .cash:
            pictured(RewardPicture.fileSource("moneypack.handful")) { symbol(.coin) }
        case .xp(let n):
            pictured(RewardPicture.fileSource("reward.xp." + (n >= 250 ? "250" : "200")) ?? RewardPicture.fileSource("icon.xpstar")) { symbol(.star) }
        case .other:
            pictured(RewardPicture.fileSource("icon.gift")) { symbol(.gift) }
        }
    }

    @ViewBuilder private func piece(_ def: ArtifactDef) -> some View {
        pictured(RewardPicture.catalogueSource(.artifact, def.id)) { ItemArt(artifact: def, size: size * 0.8) }
    }

    @ViewBuilder private func worn(_ look: AvatarLook, whole: Bool) -> some View {
        if whole {
            HalfBodyAvatar(look: look, width: size * 0.9).frame(width: size, height: size, alignment: .bottom).clipped()
        } else {
            HalfBodyAvatar(look: look, width: size * 1.6).offset(y: -size * 0.2).frame(width: size, height: size, alignment: .top).clipped()
        }
    }

    private func fitted(_ p: Image) -> some View { p.resizable().scaledToFit().frame(width: size, height: size) }
    private func filled(_ p: Image, anchor: Alignment) -> some View { p.resizable().scaledToFill().frame(width: size, height: size, alignment: anchor).clipped() }

    private func pictured<Fallback: View>(_ source: ArtSource?, fill: Bool = false, tall: Bool = false, @ViewBuilder fallback: @escaping () -> Fallback) -> some View {
        let shown = CGSize(width: size, height: size)
        return ArtLoaded(source: source, size: tall ? PictureFill.tallDecodeSize(shown) : shown) { phase in
            switch phase {
            case .image(let p): if fill { filled(p, anchor: tall ? .top : .center) } else { fitted(p) }
            case .loading: ArtPlaceholder(shape: .rounded(0.22)).frame(width: size, height: size)
            case .missing: fallback()
            }
        }
    }

    private func symbol(_ icon: MBIcon) -> some View {
        MBIconView(icon, size: size * 0.44, color: item.tint)
    }

    static func catalogueSource(_ c: ArtCategory, _ id: String) -> ArtSource? { ArtLibrary.catalogueSource(c, id) }

    static func fileSource(_ name: String) -> ArtSource? { ArtAsset.source(name) }

    static func goldTier(_ n: Int) -> Int {
        let tiers: [Int] = [12, 18, 24, 40, 55]
        return tiers.min { (a: Int, b: Int) -> Bool in abs(a - n) < abs(b - n) } ?? 12
    }
}

struct RewardThumb: View {
    var item: Unlockable
    var size: CGFloat = 44
    var opensPreview: Bool = true
    var dimmed: Bool = false
    var lock: String? = nil
    @Environment(GameStore.self) var store
    @Environment(\.popupClose) private var popupClose
    @Environment(\.mbAccent) private var accent

    var body: some View {
        if opensPreview {
            Button { MBHaptics.play(.tick); store.showReward(item, links: popupClose == nil, lock: lock) } label: {
                tile.contentShape(Rectangle()).accessibilityElement(children: .ignore)
            }
                .buttonStyle(MBPressStyle())
                .accessibilityLabel(item.title)
                .accessibilityHint("Shows what it is")
        } else {
            tile.accessibilityHidden(true)
        }
    }

    private var rarity: MBRarity? { item.rarity.map { (r: BoxRarity) -> MBRarity in MBRarity(r) } }

    private var edge: Color {
        guard let rarity else { return MB.hairStrong }
        return accent == MBAccent.store ? rarity.vivid : rarity.color
    }

    private var tile: some View {
        let shape = RoundedRectangle(cornerRadius: size * 0.22, style: .continuous)
        return RewardPicture(item: item, size: size * 0.88)
            .frame(width: size, height: size)
            .background(shape.fill(MB.well))
            .clipShape(shape)
            .overlay(shape.strokeBorder(edge, lineWidth: rarity == nil ? 1 : 1.5))
            .shadow(color: (rarity?.color ?? .clear).opacity((rarity?.glowOpacity ?? 0) / 2), radius: rarity?.glowRadius ?? 0)
            .saturation(dimmed ? 0 : 1)
            .opacity(dimmed ? 0.5 : 1)
    }
}

struct RewardChip: View {
    var item: Unlockable
    var text: String
    var size: CGFloat = 30
    var dimmed: Bool = false
    var opensPreview: Bool = true

    var body: some View {
        HStack(spacing: MB.Space.xs) {
            RewardThumb(item: item, size: size, opensPreview: opensPreview, dimmed: dimmed)
            Text(text).mbText(.smallFigure, color: dimmed ? MB.inkFaint : MB.ink).lineLimit(1).minimumScaleFactor(0.7)
        }
        .accessibilityElement(children: .combine)
    }
}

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

    private var companyBackdrop: SeasonReward? {
        if case .reward(let r, _) = item, r.kind == .backdrop, r.fitsCompany { return r }
        return nil
    }

    var body: some View {
        let card: CardDef? = item.asCard
        Group {
            if size.width < 200, wornLook == nil, companyBackdrop != nil || card?.kind == .company {
                CompanyCardPortrait(name: LookKit.company(store).isEmpty ? "Your company" : LookKit.company(store), def: card, backdrop: companyBackdrop)
            } else if let companyBackdrop {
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

    private func onPlayer(look: AvatarLook, card: CardDef?) -> some View {
        let shape = RoundedRectangle(cornerRadius: framed ? MB.Radius.card : 0, style: .continuous)
        let frameColor: Color = item.rarity.map { (r: BoxRarity) -> Color in MBRarity(r).color } ?? MB.hairStrong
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
        .overlay(shape.strokeBorder(frameColor.opacity(framed ? 1 : 0), lineWidth: 1.5))
    }
}

enum RewardPlace {
    case shelf, wardrobe, company, wallet, bank, pass
}

private struct RewardPlaceOpenerKey: EnvironmentKey { static let defaultValue: ((RewardPlace) -> Void)? = nil }
extension EnvironmentValues {
    var rewardPlaceOpener: ((RewardPlace) -> Void)? {
        get { self[RewardPlaceOpenerKey.self] }
        set { self[RewardPlaceOpenerKey.self] = newValue }
    }
}

struct RewardReveal: Identifiable {
    let id = UUID()
    var title: String
    var items: [Unlockable]
    var links: Bool = true
    var lock: String? = nil
}

extension GameStore {
    func showReward(_ item: Unlockable, links: Bool = true, lock: String? = nil) {
        let r = RewardReveal(title: "", items: [item], links: links, lock: lock)
        if let open = rewardReveal, !open.title.isEmpty { rewardQueue.append(r) } else { rewardReveal = r }
    }

    func showRewards(_ title: String, _ items: [Unlockable]) {
        guard !items.isEmpty else { return }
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
        case .shelf: openProfile()
        case .wardrobe: push(.customise)
        case .company: openCompanyLook()
        case .wallet: openStore()
        case .bank: openApp(.bank)
        case .pass: openGoals(tab: .pass)
        }
    }
}

enum RewardUse {
    case wear(SeasonReward)
    case character(SeasonReward, AvatarLook)
    case profileCard(ArtifactItem)
    case companyCard(ArtifactItem)
    case kept(String, RewardPlace?)
    case later(String)

    @MainActor static func of(_ item: Unlockable) -> RewardUse {
        let pass: SeasonPass = SeasonModel.shared.pass
        switch item {
        case .reward(let r, _):
            let mine: Bool = SeasonModel.shared.owns(r.id) || AvatarOwnership().owns(r.id)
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
            case .profileCard, .bankCard, .screenBackground: return .kept("Goes to your wardrobe.", .wardrobe)
            case .companyCard: return .kept("Goes to your companies.", .company)
            case .artifact: return .kept("Goes to Cards and collectibles.", .shelf)
            case .badge: return .kept("Shows on your profile.", nil)
            case .buildingStyle: return .kept("Choose it on a company's building.", nil)
            case .advisorLine: return .kept("Your advisor uses it from now on.", nil)
            }
        case .piece(let i):
            guard StoreSession.shared.state.cabinet.contains(i.id) else { return .kept("No longer on your shelf.", nil) }
            if let d = CardCatalog.def(forItem: i.id) { return d.kind == .profile ? .profileCard(i) : .companyCard(i) }
            return .kept("Under Cards and collectibles.", .shelf)
        case .pieceDef, .card: return .kept("Goes under Cards and collectibles once you own it.", .shelf)
        case .box: return .kept("Waits in the Store.", .wallet)
        case .gold: return .kept("Added to your gold.", .wallet)
        case .cash: return .kept("In your personal account.", .bank)
        case .xp: return .kept("Added to your level.", .pass)
        case .other: return .kept("", nil)
        }
    }
}

struct RewardUseBar: View {
    var item: Unlockable
    var showsPlace: Bool = true
    var links: Bool = true
    var lock: String? = nil
    var listsAtOnce: Bool = false
    @Environment(GameStore.self) var store
    @Environment(OnlineSession.self) private var online
    @Environment(\.popupClose) private var popupClose
    @Environment(\.rewardPlaceOpener) private var opener
    @ObservedObject private var season = SeasonModel.shared
    @ObservedObject private var local = ProfileLocal.shared
    private let session = StoreSession.shared
    @State private var pending: PendingAction?
    @State private var choosing: Bool = false
    @State private var use: RewardUse = .kept("", nil)

    private var companies: [Company] { store.engine?.state.companies.filter { (c: Company) -> Bool in c.status.isLive } ?? [] }

    var body: some View {
        Group {
            if let lock {
                Text(lock).mbText(.caption, color: MB.inkSoft).fontWeight(.semibold).multilineTextAlignment(.center)
            } else if choosing || (listsAtOnce && targetsCompany && !companies.isEmpty) {
                companyList(use)
            } else {
                switch use {
                case .wear(let r):
                    HStack(spacing: MB.Space.s) {
                        if r.fitsPlayerCard {
                            useButton(inUse: season.pass.equipped[r.kind.rawValue] == r.id) { wear(r) }
                        } else if companies.isEmpty {
                            Text("Start a company to use it.").mbText(.caption).multilineTextAlignment(.center)
                        } else {
                            useButton(inUse: false) { onCompany(use) }
                        }
                    }
                case .character(let r, let look):
                    useButton(inUse: look == local.avatar, title: "Wear it now") { local.setAvatar(look); finish(r.title + " is on your character.") }
                case .profileCard(let i):
                    useButton(inUse: season.pass.equipped[SeasonPass.profileCardKey] == i.id) { useProfileCard(i) }
                case .companyCard:
                    if companies.isEmpty { Text("Start a company to use it.").mbText(.caption).multilineTextAlignment(.center) }
                    else { useButton(inUse: false) { onCompany(use) } }
                case .kept(let text, let place):
                    if showsPlace && !text.isEmpty { keptLine(text, place) }
                case .later(let text):
                    Text(text).mbText(.caption).multilineTextAlignment(.center)
                }
            }
        }
        .frame(maxWidth: .infinity)
        .onAppear { use = RewardUse.of(item) }
        .onChange(of: item.title) { use = RewardUse.of(item) }
        .mbConfirm($pending)
    }

    private var targetsCompany: Bool {
        switch use {
        case .wear(let r): return !r.fitsPlayerCard
        case .companyCard: return true
        default: return false
        }
    }

    private func useButton(inUse: Bool, title: String = "Use now", _ action: @escaping () -> Void) -> some View {
        Group {
            if inUse {
                MBStatusPill(text: "In use", state: .ok)
            } else {
                Button { action() } label: { Text(title).frame(maxWidth: .infinity) }
                    .buttonStyle(MBPrimaryButtonStyle(size: listsAtOnce ? .large : .small))
                    .accessibilityIdentifier("reward-use-now")
            }
        }
    }

    private func keptLine(_ text: String, _ place: RewardPlace?) -> some View {
        HStack(spacing: MB.Space.s) {
            Text(text).mbText(.caption, color: MB.gain).lineLimit(1).minimumScaleFactor(0.7)
            if let place, links {
                Button { show(place) } label: { Text("Show me").mbText(.caption, color: MB.inkSoft).fontWeight(.semibold).frame(minHeight: 30).padding(.vertical, MB.Space.s).contentShape(Rectangle()).padding(.vertical, -MB.Space.s) }
                    .buttonStyle(MBPressStyle())
                    .accessibilityIdentifier("reward-show-me")
            }
        }
    }

    private func companyList(_ use: RewardUse) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text("Which company?").mbText(.cardTitle)
            ForEach(companies) { (c: Company) in
                if c.id != companies.first?.id { MBHairline() }
                companyRow(c, use)
            }
            if !listsAtOnce {
                Button("Cancel") { choosing = false }
                    .buttonStyle(MBQuietButtonStyle(textOnly: true))
                    .frame(maxWidth: .infinity, minHeight: MB.Space.touch)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder private func companyRow(_ c: Company, _ use: RewardUse) -> some View {
        if let e = store.engine {
            let style = e.companyStyle(companyID: c.id)
            let worn: String = e.companyBackdrop(companyID: c.id)
            let now: String = SeasonRewards.item(worn).map { "Now: " + $0.title } ?? e.tradeName(c)
            let inUse: Bool = { if case .wear(let r) = use { return worn == r.id }; return false }()
            HStack(spacing: MB.Space.m) {
                LogoTile(logoID: e.companyLogoID(companyID: c.id), tradeID: c.type, hue: style.theme, mark: style.badge, size: MB.Space.touch, still: true)
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(c.name).mbText(.name).fixedSize(horizontal: false, vertical: true)
                    Text(now).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: MB.Space.s)
                if inUse {
                    MBStatusPill(text: "In use", state: .ok)
                } else {
                    Button("Use here") { apply(use, to: c) }
                        .buttonStyle(MBSecondaryButtonStyle(size: .compact))
                        .fixedSize()
                        .accessibilityLabel("Use on " + c.name)
                        .accessibilityIdentifier("reward-use-here-\(c.id)")
                }
            }
        }
    }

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
        case .notOwned, .wornElsewhere:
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
        case .notOwned, .wornElsewhere:
            store.tell("Not yours yet", name + " is not on your shelf.", tone: "warn")
        }
    }

    private func finish(_ text: String) {
        LookSync.push(online)
        store.tell("", text, tone: "good")
        use = RewardUse.of(item)
    }

    private func show(_ place: RewardPlace) {
        MBHaptics.play(.tick)
        if let opener { popupClose?(); opener(place); return }
        let s: GameStore = store
        popupClose?()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { s.open(place) }
    }
}

struct RewardFacts: View {
    var item: Unlockable
    var extra: String = ""
    var rarity: BoxRarity? = nil

    var body: some View {
        VStack(spacing: MB.Space.xxs) {
            HStack(spacing: MB.Space.s) {
                if let r = rarity ?? item.rarity {
                    let tone: MBRarity = MBRarity(r)
                    Text(r.title).mbText(.pill, color: tone.ink)
                        .padding(.horizontal, 8).frame(minHeight: 20)
                        .background(Capsule().fill(tone.color))
                }
                if !extra.isEmpty { Text(extra).mbText(.caption, color: item.tint).fontWeight(.semibold) }
            }
            Text(item.title).mbText(.screenTitle).multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.7)
            Text(item.kindLine).mbText(.caption, color: MB.inkSoft).multilineTextAlignment(.center).lineLimit(1).minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }
}

struct RewardRevealCard: View {
    var reveal: RewardReveal
    @Environment(\.popupClose) private var popupClose
    @Environment(\.rewardPlaceOpener) private var opener
    @Environment(GameStore.self) private var store
    @State private var index: Int = 0
    @State private var direction: CGFloat = 0
    @State private var landed: Bool = false
    @Environment(\.ledgerReduceMotion) private var reduceMotion

    private var isClaim: Bool { !reveal.title.isEmpty }

    static func added(_ item: Unlockable) -> String? {
        switch item {
        case .gold: return "Already added to your gold"
        case .cash: return "Already in your personal account"
        case .xp: return "Already added to your level"
        default: return nil
        }
    }

    static func split(_ items: [Unlockable]) -> (shown: [Unlockable], added: [Unlockable]) {
        let shown: [Unlockable] = items.filter { added($0) == nil }
        if shown.isEmpty { return (items, []) }
        return (shown, items.filter { added($0) != nil })
    }

    var body: some View {
        let parts = Self.split(reveal.items)
        let items: [Unlockable] = parts.shown
        let at: Int = min(max(0, index), max(0, items.count - 1))
        VStack(spacing: MB.Space.m) {
            if items.count > 1 {
                Text("\(at + 1) of \(items.count) rewards").mbText(.caption, color: MB.inkSoft)
                ScrollView(.horizontal) {
                    HStack(spacing: MB.Space.s) {
                        ForEach(Array(items.enumerated()), id: \.offset) { (i: Int, it: Unlockable) in
                            Button { step(to: i, from: at) } label: {
                                RewardThumb(item: it, size: 48, opensPreview: false)
                                    .overlay(RoundedRectangle(cornerRadius: 48 * 0.22, style: .continuous).strokeBorder(i == at ? MB.ink : Color.clear, lineWidth: 2))
                            }
                            .buttonStyle(MBPressStyle())
                            .accessibilityLabel(it.title)
                            .accessibilityAddTraits(i == at ? .isSelected : [])
                        }
                    }
                    .padding(.horizontal, 2).padding(.vertical, 2)
                }
                .scrollIndicators(.hidden)
            }
            if !items.isEmpty {
                page(items[at], added: parts.added)
                    .id(at)
                    .transition(reduceMotion ? .opacity : .asymmetric(
                        insertion: .offset(x: 12 * direction).combined(with: .opacity),
                        removal: .opacity))
            }
        }
        .frame(maxWidth: .infinity)
        .animation(reduceMotion ? MBMotion.fade : MBMotion.enter, value: at)
        .mbSheetTitle(isClaim ? reveal.title : (items.count == 1 ? "" : "Rewards"))
        .mbSheetCross()
        .task {
            guard isClaim, !landed else { return }
            try? await Task.sleep(nanoseconds: 120_000_000)
            withAnimation(reduceMotion ? MBMotion.fade : MBMotion.reward) { landed = true }
            MBHaptics.play(.rewardRise)
            MBSound.play(.reward)
        }
    }

    private func page(_ item: Unlockable, added: [Unlockable]) -> some View {
        let lifted: Bool = !isClaim || landed
        let use: RewardUse = RewardUse.of(item)
        return VStack(alignment: .leading, spacing: MB.Space.m) {
            RewardStage(item: item, size: CGSize(width: 340, height: 360), framed: false)
                .clipShape(RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous))
                .scaleEffect(lifted || reduceMotion ? 1 : 0.6)
                .opacity(lifted ? 1 : 0)
                .frame(maxWidth: .infinity)
            VStack(alignment: .leading, spacing: MB.Space.xs) {
                HStack(alignment: .firstTextBaseline, spacing: MB.Space.s) {
                    Text(item.title).mbText(.momentTitle).fixedSize(horizontal: false, vertical: true)
                    if let r = item.rarity {
                        let tone: MBRarity = MBRarity(r)
                        Text(r.title).mbText(.pill, color: tone.ink)
                            .padding(.horizontal, 8).frame(minHeight: 20)
                            .background(Capsule().fill(tone.color))
                    }
                }
                Text(item.note.isEmpty ? item.kindLine : item.note).mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            }
            .accessibilityElement(children: .combine)
            ForEach(Array(added.enumerated()), id: \.offset) { (_: Int, extra: Unlockable) in
                MBHairline()
                addedRow(extra)
            }
            RewardUseBar(item: item, links: reveal.links, lock: reveal.lock, listsAtOnce: true)
            foot(use)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func addedRow(_ item: Unlockable) -> some View {
        HStack(spacing: MB.Space.m) {
            RewardThumb(item: item, size: MB.Space.touch, opensPreview: false)
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                Text(item.title).mbText(.name)
                Text(Self.added(item) ?? "").mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: MB.Space.s)
            if reveal.links, case .kept(_, let place?) = RewardUse.of(item) {
                Button("Show me \u{203A}") { show(place) }
                    .buttonStyle(MBQuietButtonStyle(textOnly: true))
                    .fixedSize()
                    .accessibilityIdentifier("reward-show-me")
            }
        }
    }

    @ViewBuilder private func foot(_ use: RewardUse) -> some View {
        switch use {
        case .character:
            line("It stays in your wardrobe if you close this.")
        case .wear, .profileCard, .companyCard:
            VStack(spacing: MB.Space.xxs) {
                Button("Not now") { popupClose?() }
                    .buttonStyle(MBQuietButtonStyle(textOnly: true))
                    .frame(minHeight: MB.Space.touch)
                    .accessibilityIdentifier("reward-not-now")
                line("It stays in your wardrobe")
            }
            .frame(maxWidth: .infinity)
        case .kept, .later:
            line("It stays yours if you close this.")
        }
    }

    private func line(_ words: String) -> some View {
        Text(words).mbText(.caption, color: MB.inkSoft).multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity)
    }

    private func show(_ place: RewardPlace) {
        MBHaptics.play(.tick)
        if let opener { popupClose?(); opener(place); return }
        let s: GameStore = store
        popupClose?()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { s.open(place) }
    }

    private func step(to i: Int, from at: Int) {
        guard i != at else { return }
        MBHaptics.play(.select)
        direction = i > at ? 1 : -1
        index = i
    }
}

extension View {
    func rewardRevealPopup(_ store: GameStore) -> some View {
        mbSheet(item: Binding<RewardReveal?>(get: { LaunchState.shared.menuOpen ? nil : store.rewardReveal }, set: { (v: RewardReveal?) -> Void in if v == nil { store.rewardClosed() } else { store.rewardReveal = v } }), detent: .page) { (r: RewardReveal) -> AnyView in
            AnyView(RewardRevealCard(reveal: r).environment(store))
        }
    }
}

extension ServerGiftReward {
    var unlockables: [Unlockable] {
        var out: [Unlockable] = []
        if gold > 0 { out.append(.gold(gold)) }
        for kind in BoxKind.allCases {
            if let n = boxes[kind.rawValue], n > 0 { out += Array(repeating: Unlockable.box(kind), count: min(n, 10)) }
        }
        for id in items { out.append(Unlockable(itemID: id) ?? .other("A cosmetic")) }
        return out
    }
}
