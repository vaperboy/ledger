import SwiftUI
import GameCore
import Simulation
import Businesses

enum LookSide: String, Hashable {
    case card = "Card", home = "Home", profile = "Profile"

    var switches: [LookSide] {
        switch self {
        case .card: return [.card, .home]
        case .home: return [.home, .profile]
        case .profile: return []
        }
    }

    var pageTitle: String {
        switch self {
        case .card: return "Bank card"
        case .home: return "Backdrop"
        case .profile: return "Card picture"
        }
    }

    static let behind = "Behind your pages. The Map and phone apps keep their own colours."
}

struct MyCardPage: View {
    @Environment(GameStore.self) var store
    @ObservedObject private var season = SeasonModel.shared
    @ObservedObject private var local = ProfileLocal.shared
    @ObservedObject private var avatars = AvatarModel.shared
    private let session = StoreSession.shared
    @State private var route: MyLookRoute?
    @State private var room: CGFloat = 320

    var body: some View {
        MBScroll(lazy: false) {
            if let e = store.engine {
                content(e)
            }
        }
        .mbScreen(title: "Name, card and more", accent: PhoneApp.profile.mbAccent, titleVisible: false, trailing: { MBGoldPill(id: "wardrobe") })
        .navigationDestination(item: $route) { (r: MyLookRoute) in
            switch r {
            case .name(let id): MyNamePage(picked: id)
            case .stage(let side, let id): LookStagePage(side: side, picked: id)
            case .company(let id): CompanyLookPage(companyID: id)
            default: MyThingsPage()
            }
        }
    }

    private func content(_ e: GameEngine) -> some View {
        let data: PlayerCardData = PlayerCardData.mine(e, store: store)
        let companies: [Company] = e.state.companies.filter { (c: Company) -> Bool in c.status.isLive }
        let summary = WardrobeSummary.make(local: local, season: season, avatars: avatars, cabinet: session.state.cabinet, look: local.avatar)
        let emblemItem: WardrobeItem? = summary.flairs.first(where: \.worn)
        let pictureItem: WardrobeItem? = (summary.backdrops + summary.cards).first(where: \.worn)
        let cardID: String = MBSkinCatalog.skin(season.pass.equipped[SeasonReward.Kind.bankCard.rawValue]).id
        let card: String = MBSkinCatalog.skin(cardID).title
        let groundID: String = PlayerLook.equippedBackgroundID()
        let ground: String = MBSkinCatalog.background(groundID).title
        let outfit: WardrobeItem? = summary.outfits.first(where: \.worn)
        return VStack(alignment: .leading, spacing: MB.Space.m) {
            PlayerCardFace(data: data, width: min(room, 300))
                .frame(maxWidth: .infinity)
            HStack(spacing: MB.Space.s) {
                VStack(alignment: .leading, spacing: 0) {
                    Text("Your card").mbText(.pageTitle, color: MB.ink).accessibilityAddTraits(.isHeader)
                    Text("Other players see this.").mbText(.body, color: MB.inkSoft)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                ShareLink(item: PlayerCardShare(data: data), preview: SharePreview(data.name)) { Text("Share") }
                    .buttonStyle(MBPrimaryButtonStyle(size: .large))
                    .fixedSize()
                    .accessibilityIdentifier("wardrobe-share")
            }
            VStack(spacing: 0) {
                row("Name and emblem", local.shown(e.state.player.name) + ", " + (emblemItem?.title ?? "No emblem"), "wardrobe-name", { route = .name(nil) }) {
                    MyLookThumb(item: emblemItem)
                }
                MBHairline()
                row("Card picture", pictureItem?.title ?? "Your own rooms", "wardrobe-picture", { route = .stage(.profile, nil) }) {
                    MyLookThumb(item: pictureItem)
                }
            }
            Text("Around the game").mbText(.name, color: MB.ink).accessibilityAddTraits(.isHeader)
            VStack(spacing: 0) {
                row("Bank card", card, "wardrobe-bankcard", { route = .stage(.card, nil) }) {
                    BankCardFace(cardID: cardID, balance: "", digits: "", width: MBRowMetrics.slot)
                }
                MBHairline()
                row("Backdrop", ground, "wardrobe-backdrop", { route = .stage(.home, nil) }) {
                    LookBackdrop(backgroundID: groundID)
                        .frame(width: MBRowMetrics.slot, height: MBRowMetrics.slot)
                        .clipShape(RoundedRectangle(cornerRadius: MB.Radius.control, style: .continuous))
                }
                if let first = companies.first {
                    MBHairline()
                    row("Company logos and pictures", companies.count == 1 ? "1 company" : "\(companies.count) companies", "wardrobe-companies", { route = .company(first.id) }) {
                        LogoTile(logoID: e.companyLogoID(companyID: first.id), tradeID: first.type, hue: "", mark: "", size: MBRowMetrics.slot)
                    }
                }
                MBHairline()
                row("My things", "See or sell what you own", "wardrobe-things", { route = .things }) {
                    MyLookThumb(item: outfit)
                }
            }
        }
        .onGeometryChange(for: CGFloat.self) { (g: GeometryProxy) -> CGFloat in g.size.width } action: { (w: CGFloat) in room = w }
    }

    private func row<Picture: View>(_ title: String, _ detail: String, _ identifier: String, _ open: @escaping () -> Void,
                                    @ViewBuilder picture: () -> Picture) -> some View {
        let thumb: Picture = picture()
        return Button { MBHaptics.play(.tick); open() } label: {
            MBRow(title: title, subtitle: detail, chevron: true, leading: { thumb }, trailing: { EmptyView() })
        }
        .buttonStyle(MBRowButtonStyle())
        .accessibilityIdentifier(identifier)
    }
}

struct MyLookThumb: View {
    var item: WardrobeItem?

    var body: some View {
        ZStack {
            if let item {
                WardrobeItemArt(item: item)
            } else {
                Color.clear
            }
        }
        .frame(width: MBRowMetrics.slot, height: MBRowMetrics.slot)
        .clipShape(RoundedRectangle(cornerRadius: MB.Radius.control, style: .continuous))
        .accessibilityHidden(true)
    }
}

struct MyNamePage: View {
    @Environment(GameStore.self) var store
    @ObservedObject private var season = SeasonModel.shared
    @ObservedObject private var local = ProfileLocal.shared
    private let session = StoreSession.shared
    @ObservedObject private var avatars = AvatarModel.shared
    @State private var renaming = false
    @State private var pickedID: String?
    @State private var tryOn: TryOnRequest?
    @State private var shortOfGold = false
    @State private var shortNeed = 0

    init(picked: String? = nil) { _pickedID = State(initialValue: picked) }

    var body: some View {
        let flairs: [WardrobeItem] = WardrobeSummary.make(local: local, season: season, avatars: avatars, cabinet: session.state.cabinet, look: local.avatar).flairs
        let picked: WardrobeItem? = flairs.first { (i: WardrobeItem) -> Bool in i.id == pickedID } ?? flairs.first { (i: WardrobeItem) -> Bool in i.worn }
        MBScroll(lazy: false) {
            VStack(alignment: .leading, spacing: MB.Space.m) {
                if let e = store.engine {
                    let trial: [String: String] = picked.map { (i: WardrobeItem) -> [String: String] in [SeasonReward.Kind.richListFlair.rawValue: i.id] } ?? [:]
                    PlayerCardFace(data: PlayerCardData.mine(e, store: store, trial: trial), width: 220)
                        .frame(maxWidth: .infinity)
                    Button("Change username") { MBHaptics.play(.tick); renaming = true }
                        .buttonStyle(MBSecondaryButtonStyle(size: .large))
                        .frame(maxWidth: .infinity)
                        .accessibilityIdentifier("wardrobe-username")
                }
                Text("Emblem").mbText(.name, color: MB.ink).accessibilityAddTraits(.isHeader)
                if flairs.isEmpty {
                    MBEmptyState.nothingYet(title: "Emblems come from the rich list and the Season Pass.")
                } else {
                    if let item = picked { action(item) }
                    LookChoiceRow(items: flairs, pickedID: picked?.id, onPick: { (i: WardrobeItem) in pickedID = i.id })
                }
            }
        }
        .mbScreen(title: "Name and emblem", accent: PhoneApp.profile.mbAccent, trailing: { MBGoldPill(id: "wardrobe") })
        .usernameChange(isPresented: $renaming)
        .cosmeticTryOn($tryOn, onShort: { (price: Int) in shortNeed = price; shortOfGold = true })
        .mbSheet(isPresented: $shortOfGold, title: "Not enough gold", detent: .page) {
            ShortOfGoldCard(needed: shortNeed, onPacks: { shortOfGold = false; StorePurchase.afterPopup { store.openStoreGold() } })
        }
    }

    private func action(_ item: WardrobeItem) -> some View {
        HStack(spacing: MB.Space.s) {
            VStack(alignment: .leading, spacing: 0) {
                Text(item.title).mbText(.momentTitle, color: MB.ink).lineLimit(2)
                Text(item.worn ? "In use" : item.owned ? "It is yours." : item.how).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if item.worn {
                Button("Take off") { season.unequip(.richListFlair) }
                    .buttonStyle(MBSecondaryButtonStyle(size: .large))
                    .fixedSize()
                    .accessibilityIdentifier("wardrobe-take-off")
            } else if item.owned {
                Button("Use it") { MBHaptics.play(.stamp); _ = season.equip(item.id) }
                    .buttonStyle(MBPrimaryButtonStyle(size: .large))
                    .fixedSize()
                    .accessibilityIdentifier("wardrobe-use")
            } else if let price = item.price {
                Button("Buy for " + StoreText.gold(price)) { if let request = TryOnRequest(itemID: item.id) { tryOn = request } }
                    .buttonStyle(MBPrimaryButtonStyle(size: .large))
                    .fixedSize()
                    .accessibilityIdentifier("wardrobe-buy")
            }
        }
    }
}

struct LookWorn: ViewModifier {
    var backgroundID: String?

    func body(content: Content) -> some View {
        if let backgroundID {
            content
                .environment(\.mbScreenBackground, MBSkinCatalog.background(backgroundID))
                .environment(\.mbPalette, MBPalette.dressed(PlayerLook.forBackground(id: backgroundID)))
        } else {
            content
        }
    }
}

struct LookStagePage: View {
    @Environment(GameStore.self) var store
    @ObservedObject private var season = SeasonModel.shared
    @ObservedObject private var local = ProfileLocal.shared
    @ObservedObject private var avatars = AvatarModel.shared
    private let session = StoreSession.shared
    @State private var side: LookSide
    @State private var pickedID: String?
    @State private var tryOn: TryOnRequest?
    @State private var shortOfGold = false
    @State private var shortNeed = 0
    @State private var room: CGFloat = 320
    private let kind: LookSide

    init(side: LookSide, picked: String? = nil) {
        kind = side
        _side = State(initialValue: side)
        _pickedID = State(initialValue: picked)
    }

    private var items: [WardrobeItem] {
        if kind == .profile {
            let summary = WardrobeSummary.make(local: local, season: season, avatars: avatars, cabinet: session.state.cabinet, look: local.avatar)
            return WardrobeOrder.sorted(summary.backdrops + summary.cards)
        }
        let skins: SkinEquipSummary = SkinEquipSummary.make(season.pass, level: max(store.engine?.playerLevel.level ?? 1, AvatarModel.shared.bestLevel),
                                                            ownsPass: season.premiumSeason != nil)
        let tiles: [SkinTile] = kind == .card ? skins.cards : skins.backgrounds
        let list: [WardrobeItem] = tiles.compactMap { (t: SkinTile) -> WardrobeItem? in
            guard let skin = MBSkinCatalog.item(t.id) ?? (t.id == MBSkinCatalog.defaultBackground.id ? MBSkinCatalog.defaultBackground : nil) else { return nil }
            return WardrobeItem(id: t.id, title: t.title, owned: t.owned, worn: t.equipped, how: t.unlockLine, source: .other, rarity: t.rarity,
                                art: .skin(skin), price: t.owned ? nil : t.price, theme: skin.theme ?? "")
        }
        return WardrobeOrder.sorted(list)
    }

    var body: some View {
        let list: [WardrobeItem] = items
        let picked: WardrobeItem? = list.first { (i: WardrobeItem) -> Bool in i.id == pickedID } ?? list.first { (i: WardrobeItem) -> Bool in i.worn } ?? list.first
        MBScroll(lazy: false) {
            VStack(spacing: MB.Space.m) {
                if !kind.switches.isEmpty {
                    MBSegmented(selection: $side, items: kind.switches, title: { (s: LookSide) -> String in s.rawValue }, style: .tabs, label: "Where it shows",
                                identifier: { (s: LookSide) -> String in "wardrobe-look-" + s.rawValue })
                        .editorTabSize()
                }
                stage(picked)
                if let picked { named(picked) }
                LookChoiceRow(items: list, pickedID: picked?.id, tileWidth: 104, onPick: { (i: WardrobeItem) in pickedID = i.id })
            }
            .frame(maxWidth: .infinity)
            .onGeometryChange(for: CGFloat.self) { (g: GeometryProxy) -> CGFloat in g.size.width } action: { (w: CGFloat) in room = w }
        }
        .mbScreen(title: kind.pageTitle, accent: PhoneApp.profile.mbAccent, titleVisible: false, trailing: { MBGoldPill(id: "wardrobe") })
        .modifier(LookWorn(backgroundID: kind == .home ? picked?.id : nil))
        .cosmeticTryOn($tryOn, onShort: { (price: Int) in shortNeed = price; shortOfGold = true })
        .mbSheet(isPresented: $shortOfGold, title: "Not enough gold", detent: .page) {
            ShortOfGoldCard(needed: shortNeed, onPacks: { shortOfGold = false; StorePurchase.afterPopup { store.openStoreGold() } })
        }
    }

    @ViewBuilder private func stage(_ picked: WardrobeItem?) -> some View {
        let wornCard: String = MBSkinCatalog.skin(season.pass.equipped[SeasonReward.Kind.bankCard.rawValue]).id
        switch (kind, side) {
        case (.card, .card):
            if let e = store.engine {
                BankCardFace(cardID: picked?.id ?? wornCard, balance: e.homeCurrency.amount(e.state.accountBalance), digits: HomeSummary.cardDigits(e), width: min(room, 360))
                    .accessibilityIdentifier("skin-preview")
            }
        case (.card, _):
            HomeLookPreview(backgroundID: PlayerLook.equippedBackgroundID(), cardID: picked?.id ?? wornCard)
        case (.home, .home):
            if let e = store.engine {
                WorthCard(cardID: wornCard, summary: worth(e), width: min(room, 360), openRecords: {}, openBank: {})
                    .allowsHitTesting(false)
                    .padding(.vertical, MB.Space.xxl)
                    .accessibilityIdentifier("skin-preview")
            }
        case (.home, _):
            if let e = store.engine {
                PlayerCardFace(data: PlayerCardData.mine(e, store: store), width: min(room, 260))
                    .accessibilityIdentifier("skin-preview")
            }
        case (.profile, _):
            if let e = store.engine {
                PlayerCardFace(data: PlayerCardData.mine(e, store: store, trial: trial(picked)), width: min(room, 260))
                    .accessibilityIdentifier("skin-preview")
            }
        }
    }

    private func worth(_ e: GameEngine) -> MBGlossCardSummary {
        MBGlossCardSummary(label: "Net worth", amount: e.netWorth.total, currency: e.homeCurrency, change: nil, changeShare: nil, changeCaption: "",
                           cash: e.state.accountBalance, digits: HomeSummary.cardDigits(e), spoken: "Net worth")
    }

    private func trial(_ picked: WardrobeItem?) -> [String: String] {
        guard let picked else { return [:] }
        switch picked.art {
        case .backdrop(let r): return [SeasonReward.Kind.backdrop.rawValue: r.id]
        case .card(let d): return [SeasonPass.profileCardKey: d.id, SeasonReward.Kind.backdrop.rawValue: ""]
        default: return [:]
        }
    }

    static func line(_ item: WardrobeItem, side: LookSide) -> String {
        let rare: String = item.rarity.map { (r: MBRarity) -> String in r.title + ". " } ?? ""
        if !item.owned && item.price == nil { return rare + item.how }
        switch side {
        case .card: return rare + "For your Home."
        case .home: return rare + LookSide.behind
        case .profile: return rare + "Behind you on your card."
        }
    }

    private func named(_ item: WardrobeItem) -> some View {
        HStack(spacing: MB.Space.s) {
            VStack(alignment: .leading, spacing: 0) {
                Text(item.title).mbText(.pageTitle, color: MB.ink).lineLimit(2).minimumScaleFactor(0.7).accessibilityAddTraits(.isHeader)
                Text(Self.line(item, side: kind)).mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if item.owned && !item.worn {
                Button("Use it") { use(item) }
                    .buttonStyle(MBPrimaryButtonStyle(size: .large))
                    .fixedSize()
                    .accessibilityIdentifier("wardrobe-use")
            } else if item.owned && kind == .profile {
                Button("Take off") { takeOff(item) }
                    .buttonStyle(MBSecondaryButtonStyle(size: .large))
                    .fixedSize()
                    .accessibilityIdentifier("wardrobe-take-off")
            } else if let price = item.price, !item.owned {
                Button("Buy for " + StoreText.gold(price)) { if let request = TryOnRequest(itemID: item.id) { tryOn = request } }
                    .buttonStyle(MBPrimaryButtonStyle(size: .large))
                    .fixedSize()
                    .accessibilityIdentifier("wardrobe-buy")
            }
        }
    }

    private func use(_ item: WardrobeItem) {
        MBHaptics.play(.select)
        MBSound.play(.tap)
        switch item.art {
        case .card:
            season.unequip(.backdrop)
            _ = season.equipProfileCard(item.id)
        case .backdrop:
            _ = season.equip(item.id)
        default:
            _ = season.equip(item.id, replacing: true)
        }
        pickedID = nil
    }

    private func takeOff(_ item: WardrobeItem) {
        if case .card = item.art {
            _ = season.equipProfileCard(nil)
        } else {
            season.unequip(.backdrop)
        }
    }
}

struct MyThing: Identifiable, Equatable {
    var id: String
    var title: String
    var using: String
    var count: Int
    var route: MyLookRoute?
}

enum MyThings {
    static func rows(clothes: (String, Int), cards: (String, Int), backdrops: (String, Int), emblems: (String, Int), pictures: (String, Int),
                     forCompanies: (String, Int), badges: Int, companyID: Int?) -> [MyThing] {
        var out: [MyThing] = [
            MyThing(id: "clothes", title: "Clothes", using: clothes.0, count: clothes.1, route: .clothes),
            MyThing(id: "cards", title: "Bank cards", using: cards.0, count: cards.1, route: .stage(.card, nil)),
            MyThing(id: "backdrops", title: "Backdrops", using: backdrops.0, count: backdrops.1, route: .stage(.home, nil)),
            MyThing(id: "emblems", title: "Emblems", using: emblems.0, count: emblems.1, route: .name(nil)),
            MyThing(id: "pictures", title: "Card pictures", using: pictures.0, count: pictures.1, route: .stage(.profile, nil)),
            MyThing(id: "companies", title: "For your companies", using: forCompanies.0, count: forCompanies.1,
                    route: companyID.map { (id: Int) -> MyLookRoute in .company(id) }),
        ]
        if badges > 0 { out.append(MyThing(id: "badges", title: "Badges", using: "You earned these. Not for sale.", count: badges, route: nil)) }
        return out
    }

    static func heading(_ rows: [MyThing]) -> String {
        let n: Int = rows.reduce(0) { $0 + $1.count }
        return n == 1 ? "1 thing is yours" : "\(n) things are yours"
    }
}

struct MyThingsPage: View {
    @Environment(GameStore.self) var store
    @ObservedObject private var season = SeasonModel.shared
    @ObservedObject private var local = ProfileLocal.shared
    @ObservedObject private var avatars = AvatarModel.shared
    private let session = StoreSession.shared
    @State private var route: MyLookRoute?

    private func rows(_ e: GameEngine) -> [MyThing] {
        let summary = WardrobeSummary.make(local: local, season: season, avatars: avatars, cabinet: session.state.cabinet, look: local.avatar)
        let skins = SkinEquipSummary.make(season.pass, level: max(e.playerLevel.level, AvatarModel.shared.bestLevel), ownsPass: season.premiumSeason != nil)
        let clothes: [WardrobeItem] = summary.outfits.filter(\.owned)
        let emblems: [WardrobeItem] = summary.flairs.filter(\.owned)
        let pictures: [WardrobeItem] = (summary.backdrops + summary.cards).filter(\.owned)
        let company: Company? = e.state.companies.first { (c: Company) -> Bool in c.status.isLive }
        let logos: [LogoChoice] = e.logoChoices().filter(\.unlocked)
        let worn: String = company.flatMap { (c: Company) -> String? in LogoCatalogue.logo(e.companyLogoID(companyID: c.id))?.name } ?? "No company yet"
        let badges: Int = (SeasonRewards.all + GoldCosmetics.all.map(\.item)).filter { (r: SeasonReward) -> Bool in r.kind == .badge && season.pass.owned.contains(r.id) }.count
        return MyThings.rows(
            clothes: (clothes.first(where: \.worn)?.title ?? "", clothes.count),
            cards: (MBSkinCatalog.skin(season.pass.equipped[SeasonReward.Kind.bankCard.rawValue]).title, skins.cards.filter(\.owned).count),
            backdrops: (MBSkinCatalog.background(PlayerLook.equippedBackgroundID()).title, skins.backgrounds.filter(\.owned).count),
            emblems: (emblems.first(where: \.worn)?.title ?? "Nothing on", emblems.count),
            pictures: (pictures.first(where: \.worn)?.title ?? "Your own rooms", pictures.count),
            forCompanies: (worn + (company == nil ? "" : " logo"), logos.count),
            badges: badges, companyID: company?.id)
    }

    var body: some View {
        MBScroll(lazy: false) {
            if let e = store.engine {
                let list: [MyThing] = rows(e)
                VStack(alignment: .leading, spacing: MB.Space.m) {
                    Text(MyThings.heading(list)).mbText(.pageTitle, color: MB.ink).accessibilityAddTraits(.isHeader)
                    Text("The words show what you use now. Tap one to change it or sell it.").mbText(.body, color: MB.inkSoft)
                        .fixedSize(horizontal: false, vertical: true)
                    VStack(spacing: 0) {
                        ForEach(list) { (thing: MyThing) in
                            Button {
                                guard let next = thing.route else { return }
                                MBHaptics.play(.tick)
                                route = next
                            } label: {
                                MBRow(title: thing.title, subtitle: thing.using, chevron: thing.route != nil) {
                                    Text("\(thing.count)").mbText(.bodyStrong, color: MB.inkSoft)
                                }
                            }
                            .buttonStyle(MBRowButtonStyle())
                            .accessibilityIdentifier("things-" + thing.id)
                            MBHairline()
                        }
                    }
                }
            }
        }
        .mbScreen(title: "My things", accent: PhoneApp.profile.mbAccent, trailing: { MBGoldPill(id: "wardrobe") })
        .navigationDestination(item: $route) { (r: MyLookRoute) in
            switch r {
            case .stage(let side, let id): LookStagePage(side: side, picked: id)
            case .name(let id): MyNamePage(picked: id)
            case .company(let id): CompanyLookPage(companyID: id)
            default: MyClothesPage()
            }
        }
    }
}

struct MyClothesPage: View {
    @Environment(GameStore.self) var store
    @ObservedObject private var season = SeasonModel.shared
    @ObservedObject private var local = ProfileLocal.shared
    @ObservedObject private var avatars = AvatarModel.shared
    private let session = StoreSession.shared
    @State private var pickedID: String?
    @State private var room: CGFloat = 320

    var body: some View {
        let owned: [WardrobeItem] = WardrobeSummary.make(local: local, season: season, avatars: avatars, cabinet: session.state.cabinet, look: local.avatar)
            .outfits.filter(\.owned)
        let picked: WardrobeItem? = owned.first { (i: WardrobeItem) -> Bool in i.id == pickedID } ?? owned.first { (i: WardrobeItem) -> Bool in i.worn } ?? owned.first
        MBScroll(lazy: false) {
            VStack(spacing: MB.Space.m) {
                garment(picked)
                if let item = picked {
                    Text(item.title).mbText(.pageTitle, color: MB.ink).accessibilityAddTraits(.isHeader)
                    if item.worn {
                        Text("You are wearing it. Take it off first to sell it.").mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                    } else {
                        HStack(spacing: MB.Space.s) {
                            Button("Wear it") { MBHaptics.play(.stamp); local.setAvatar(local.avatar.applying(item)) }
                                .buttonStyle(MBPrimaryButtonStyle(size: .large))
                                .accessibilityIdentifier("wardrobe-use")
                            if LookTrade.trades(item.id) {
                                Button("Sell it") { MBHaptics.play(.tick); store.openMarketLook(item.id) }
                                    .buttonStyle(MBSecondaryButtonStyle(size: .large))
                                    .accessibilityIdentifier("wardrobe-sell")
                            }
                        }
                    }
                }
                LookChoiceRow(items: owned, pickedID: picked?.id, onPick: { (i: WardrobeItem) in pickedID = i.id })
            }
            .frame(maxWidth: .infinity)
            .onGeometryChange(for: CGFloat.self) { (g: GeometryProxy) -> CGFloat in g.size.width } action: { (w: CGFloat) in room = w }
        }
        .mbScreen(title: "Clothes", accent: PhoneApp.profile.mbAccent, trailing: { MBGoldPill(id: "wardrobe") })
    }

    @ViewBuilder private func garment(_ picked: WardrobeItem?) -> some View {
        if let picked, case .outfit(let id) = picked.art, let piece = LookKit.item(id) {
            RewardPicture(item: Unlockable(piece), size: min(room * 0.7, 240))
                .accessibilityHidden(true)
        } else {
            HalfBodyAvatar(look: picked.map { (i: WardrobeItem) -> AvatarLook in local.avatar.applying(i) } ?? local.avatar, width: min(room * 0.7, 280))
        }
    }
}
