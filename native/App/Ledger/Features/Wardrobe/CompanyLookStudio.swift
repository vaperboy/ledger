import SwiftUI
import GameCore
import Businesses
import Countries
import Simulation

struct CompanyLookStudio: View {
    var companyID: Int

    @Environment(GameStore.self) var store
    @Environment(Entitlements.self) private var ent
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var season = SeasonModel.shared
    @State private var tab: BusinessTab
    @State private var trial: BusinessLook?
    @State private var pickedID: String?
    @State private var note = ""
    @State private var renaming = false
    @State private var pending: PendingAction?
    @State private var room: CGFloat = 280

    init(companyID: Int, tab: BusinessTab) {
        self.companyID = companyID
        _tab = State(initialValue: tab)
    }

    private var planPerks: Set<String> { PlanPerks.perks(owned: ent.effective.owned) }

    var body: some View {
        Group {
            if let e = store.engine, let co = e.state.company(companyID) {
                page(e, co)
            } else {
                MBEmptyState(drawing: .emptyCompanyGone, title: "This company no longer exists.", actionTitle: "Back", action: { dismiss() })
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .mbScreen(title: tab.pageTitle)
            }
        }
        .modifier(CompanyColours(companyID: companyID))
        .companyRename(companyID: companyID, isPresented: $renaming)
        .mbConfirm($pending)
        .onChange(of: tab) { _, _ in pickedID = nil; note = "" }
    }

    private func page(_ e: GameEngine, _ co: Company) -> some View {
        let now: BusinessLook = BusinessLook.of(e, co)
        let shown: BusinessLook = trial ?? now
        return MBScroll(lazy: false) {
            VStack(alignment: .leading, spacing: MB.Space.m) {
                if tab == .name {
                    nameContent(e, co, now, shown)
                } else {
                    lookContent(e, co, now, shown)
                }
                share(CompanyLookPreview.face(e, co, shown))
            }
            .frame(maxWidth: .infinity)
            .onGeometryChange(for: CGFloat.self) { (g: GeometryProxy) -> CGFloat in g.size.width } action: { (w: CGFloat) in room = w }
        }
        .mbScreen(title: tab.pageTitle, subtitle: co.name, trailing: { use(e, co, now, shown) })
    }

    @ViewBuilder private func use(_ e: GameEngine, _ co: Company, _ now: BusinessLook, _ shown: BusinessLook) -> some View {
        if shown != now {
            Button("Use it") { commit(e, co, now, shown) }
                .buttonStyle(MBQuietButtonStyle(textOnly: true))
                .accessibilityIdentifier("wardrobe-use")
        }
    }

    @ViewBuilder private func lookContent(_ e: GameEngine, _ co: Company, _ now: BusinessLook, _ shown: BusinessLook) -> some View {
        CompanyCardFace(face: CompanyLookPreview.face(e, co, shown), width: min(room, 420))
            .accessibilityIdentifier("wardrobe-business-preview")
        CompanyLookPreview(company: co, look: shown)
        MBSegmented(selection: $tab, items: BusinessTab.allCases, title: { (t: BusinessTab) -> String in t.title }, style: .tabs, label: "Business look",
                    identifier: { (t: BusinessTab) -> String in t.identifier })
            .editorTabSize()
        LookChoiceRow(items: items(e, co, shown), pickedID: pickedID, tileWidth: tab == .banner ? 124 : 92, onPick: { (i: WardrobeItem) in pick(i, now, shown) })
            .id(tab)
        if tab == .icon {
            Text(CompanyLookItems.symbolsHeading).mbText(.name, color: MB.ink).accessibilityAddTraits(.isHeader)
            LookChoiceRow(items: CompanyLookItems.symbols(e, co, shown), pickedID: pickedID, tileWidth: 92, onPick: { (i: WardrobeItem) in pick(i, now, shown) })
                .id("symbols")
        }
        if !note.isEmpty {
            Text(note).mbText(.caption, color: MB.brass).fixedSize(horizontal: false, vertical: true)
        }
    }

    @ViewBuilder private func nameContent(_ e: GameEngine, _ co: Company, _ now: BusinessLook, _ shown: BusinessLook) -> some View {
        let left: Int = e.renameCooldownLeft(companyID: co.id)
        let cur: Currency = e.currency(for: co)
        let cost: Double = e.renameCost(companyID: co.id)
        CompanyLookPicture(backdropID: shown.banner, tradeID: co.type, hue: shown.hue, height: 220)
        CompanySign(name: co.name, logoID: shown.logo, tradeID: co.type, hue: shown.hue, mark: shown.mark, style: shown.sign, lettering: shown.lettering)
        Text("Name").mbText(.name, color: MB.ink)
        Button { MBHaptics.play(.tick); renaming = true } label: {
            HStack(spacing: MB.Space.s) {
                Text(co.name).mbText(.body, color: MB.ink).lineLimit(1)
                Spacer(minLength: MB.Space.s)
                MBIconView(.edit, size: MB.Icon.m, color: MB.brass)
            }
            .padding(.horizontal, MB.Space.l)
            .frame(maxWidth: .infinity, minHeight: MB.Space.touch)
            .background(RoundedRectangle(cornerRadius: MB.Radius.stage, style: .continuous).fill(MBInk(MB.well)))
            .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
        .accessibilityLabel("Rename " + co.name)
        .accessibilityIdentifier("company-rename")
        Text(left > 0 ? "The name can change again in \(left) \(left == 1 ? "week" : "weeks"). Costs \(cur.amount(cost))."
                      : "Costs \(cur.amount(cost)); about a third of customers lose track of you. Then you wait \(GameEngine.renameCooldownWeeks) weeks.")
            .mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
        Text("Sign").mbText(.name, color: MB.ink)
        MBSegmented(selection: Binding<SignStyle>(get: { shown.sign }, set: { (v: SignStyle) in var next: BusinessLook = shown; next.sign = v; attempt(next, now) }),
                    items: SignStyle.allCases, title: { (s: SignStyle) -> String in s.rawValue.capitalized }, style: .tabs, label: "Sign",
                    identifier: { (s: SignStyle) -> String in "company-sign-" + s.rawValue })
            .editorTabSize()
        Text("Lettering").mbText(.name, color: MB.ink)
        MBSegmented(selection: Binding<SignLettering>(get: { shown.lettering }, set: { (v: SignLettering) in var next: BusinessLook = shown; next.lettering = v; attempt(next, now) }),
                    items: SignLettering.allCases, title: { (l: SignLettering) -> String in l.rawValue.capitalized }, style: .tabs, label: "Lettering",
                    identifier: { (l: SignLettering) -> String in "company-lettering-" + l.rawValue })
            .editorTabSize()
        Button("Save the sign") { commit(e, co, now, shown) }
            .buttonStyle(MBPrimaryButtonStyle(size: .large))
            .disabled(shown == now)
            .frame(maxWidth: .infinity)
            .accessibilityIdentifier("company-sign-save")
    }

    private func share(_ face: CompanyFace) -> some View {
        ShareLink(item: CompanyCardShare(face: face), preview: SharePreview("Company card")) {
            Text("Share")
        }
        .buttonStyle(MBQuietButtonStyle(textOnly: true))
        .frame(maxWidth: .infinity)
        .accessibilityIdentifier("company-card-share")
    }

    private func items(_ e: GameEngine, _ co: Company, _ shown: BusinessLook) -> [WardrobeItem] {
        switch tab {
        case .colour: return CompanyLookItems.colours(co, shown)
        case .icon: return CompanyLookItems.logos(e, co, shown, perks: planPerks)
        case .banner: return CompanyLookItems.banners(e, co, shown)
        case .name: return []
        }
    }

    private func pick(_ item: WardrobeItem, _ now: BusinessLook, _ shown: BusinessLook) {
        pickedID = item.id
        note = ""
        if item.id.hasPrefix("logo."), !item.owned {
            MBHaptics.play(.refuse)
            note = item.title + ": " + item.how
            return
        }
        attempt(shown.picking(item.id), now)
    }

    private func attempt(_ next: BusinessLook, _ now: BusinessLook) {
        withAnimation(MBMotion.enter) { trial = next == now ? nil : next }
    }

    private func commit(_ e: GameEngine, _ co: Company, _ now: BusinessLook, _ look: BusinessLook) {
        let id: Int = co.id
        let perks: Set<String> = planPerks
        let apply: () -> Void = {
            MBHaptics.play(.stamp)
            MBSound.play(.stamp)
            _ = store.act { (g: inout GameEngine) -> Void in look.save(over: now, companyID: id, perks: perks, to: &g) }
            trial = nil
            note = ""
        }
        if !look.logo.isEmpty, look.logo != now.logo, let other = e.companyUsingLogo(look.logo, besides: id)?.name {
            pending = PendingAction(title: "Replace?", message: (LogoCatalogue.logo(look.logo)?.name ?? "This logo") + " is on " + other + ". Move it here?", button: "Move", alwaysAsk: true, run: apply)
        } else {
            apply()
        }
    }
}

extension BusinessLook {
    func picking(_ itemID: String) -> BusinessLook {
        var next: BusinessLook = self
        let value: String = String(itemID.drop { (c: Character) -> Bool in c != "." }.dropFirst())
        if itemID.hasPrefix("hue.") { next.hue = value }
        else if itemID.hasPrefix("mark.") { next.mark = value; next.logo = "" }
        else if itemID.hasPrefix("logo.") { next.logo = value; next.mark = "" }
        else if itemID.hasPrefix("banner.") { next.banner = value }
        return next
    }
}

@MainActor
enum CompanyLookItems {
    static let symbolsHeading = "Symbols"

    static func colours(_ co: Company, _ shown: BusinessLook) -> [WardrobeItem] {
        let none = WardrobeItem(id: "hue.", title: "Original", owned: true, worn: shown.hue.isEmpty, how: "", source: .other, rarity: nil,
                                art: .painting(banner: shown.banner, trade: co.type, hue: ""))
        return [none] + BusinessEmblem.colours.map { (c: BusinessColourChoice) -> WardrobeItem in
            WardrobeItem(id: "hue." + c.id, title: c.name, owned: true, worn: shown.hue == c.id, how: "", source: .other, rarity: nil,
                         art: .painting(banner: shown.banner, trade: co.type, hue: c.id))
        }
    }

    private static func ownSpec(_ co: Company, _ shown: BusinessLook) -> EmblemSpec {
        BusinessEmblem.spec(tradeID: co.type, hue: shown.hue, mark: "") ?? EmblemCatalog.trade(co.type) ?? EmblemCatalog.neutral
    }

    static func logos(_ e: GameEngine, _ co: Company, _ shown: BusinessLook, perks: Set<String>) -> [WardrobeItem] {
        let none = WardrobeItem(id: "mark.", title: "Original", owned: true, worn: shown.mark.isEmpty && shown.logo.isEmpty, how: "", source: .other, rarity: nil,
                                art: .emblem(ownSpec(co, shown)))
        let logos: [WardrobeItem] = e.logoChoices(perks: perks).map { (c: LogoChoice) -> WardrobeItem in
            WardrobeItem(id: "logo." + c.id, title: c.logo.name, owned: c.unlocked, worn: shown.logo == c.id, how: c.how, source: .other, rarity: nil, art: .logo(c.id))
        }
        return [none] + WardrobeOrder.sorted(logos)
    }

    static func symbols(_ e: GameEngine, _ co: Company, _ shown: BusinessLook) -> [WardrobeItem] {
        let own: EmblemSpec = ownSpec(co, shown)
        return BusinessEmblem.icons.map { (i: BusinessIconChoice) -> WardrobeItem in
            let spec: EmblemSpec = BusinessEmblem.spec(tradeID: co.type, hue: shown.hue, mark: i.id) ?? own
            return WardrobeItem(id: "mark." + i.id, title: e.data.catalog[i.id]?.name ?? i.id, owned: true, worn: shown.mark == i.id && shown.logo.isEmpty, how: "",
                                source: .other, rarity: nil, art: .emblem(spec))
        }
    }

    static func banners(_ e: GameEngine, _ co: Company, _ shown: BusinessLook) -> [WardrobeItem] {
        let owned: [SeasonReward] = BannerChoices.owned(ownedIDs: LookKit.ownedLooks(level: e.playerLevel.level))
        let none = WardrobeItem(id: "banner.", title: "None", owned: true, worn: shown.banner.isEmpty, how: "", source: .other, rarity: nil,
                                art: .painting(banner: "", trade: co.type, hue: nil))
        return [none] + owned.map { (r: SeasonReward) -> WardrobeItem in
            WardrobeItem(id: "banner." + r.id, title: r.title, owned: true, worn: shown.banner == r.id, how: "", source: .other,
                         rarity: GoldCosmetics.cosmetic(r.id).map { (c: GoldCosmetic) -> MBRarity in MBRarity(c.rarity) }, art: .backdrop(r))
        }
    }
}

struct CompanyLookPreview: View {
    var company: Company
    var look: BusinessLook

    static func face(_ engine: GameEngine, _ company: Company, _ look: BusinessLook) -> CompanyFace {
        let review: ReviewSummary = engine.reviewSummary(company, limit: 1)
        return CompanyFace(name: company.name, detail: engine.tradeName(company) + " \u{00B7} " + engine.cityName(company), tradeID: company.type,
                           logoID: look.logo, hue: look.hue, mark: look.mark, backdropID: look.banner,
                           rating: review.enough ? NumberStyle.home.number(review.rating, decimals: 1) : "",
                           funder: FunderShared.shared.mine?.tier?.rawValue ?? "")
    }

    var body: some View {
        HStack(alignment: .top, spacing: MB.Space.s) {
            page
            block
        }
    }

    private var page: some View {
        let colours: CompanyLook = CompanyLook.of(hue: look.hue, tradeID: company.type)
        return VStack(alignment: .leading, spacing: 0) {
            CompanyBackdrop(backdropID: look.banner, tradeID: company.type)
                .frame(maxWidth: .infinity)
                .frame(height: 62)
                .clipped()
            label("Company page", colours)
        }
        .frame(maxWidth: .infinity, minHeight: 116, alignment: .topLeading)
        .background(colours.bottom)
        .overlay(alignment: .topLeading) {
            LogoTile(logoID: look.logo, tradeID: company.type, hue: look.hue, mark: look.mark, size: 36)
                .padding(.leading, MB.Space.m)
                .padding(.top, MB.Space.xxl)
        }
        .clipShape(RoundedRectangle(cornerRadius: MB.Radius.stage, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Preview of the company page")
    }

    private var block: some View {
        let colours: CompanyLook = CompanyLook.of(hue: look.hue, tradeID: company.type)
        return VStack(alignment: .leading, spacing: 0) {
            LogoTile(logoID: look.logo, tradeID: company.type, hue: look.hue, mark: look.mark, size: 40)
                .padding(MB.Space.m)
            Spacer(minLength: 0)
            label("Block in Group", colours)
        }
        .frame(maxWidth: .infinity, minHeight: 116, alignment: .topLeading)
        .background(LinearGradient(colors: [colours.top, colours.bottom], startPoint: .topLeading, endPoint: .bottomTrailing))
        .clipShape(RoundedRectangle(cornerRadius: MB.Radius.stage, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Preview of the block in Group")
    }

    private func label(_ text: String, _ colours: CompanyLook) -> some View {
        Text(text).mbText(.bodyStrong, color: colours.ink).lineLimit(1).minimumScaleFactor(0.7)
            .padding(MB.Space.m)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
    }
}

enum CompanyShowPlace: String, CaseIterable, Identifiable {
    case map, profile, rankings, marketplace, group

    var id: String { rawValue }

    var title: String {
        switch self {
        case .map: return "On the map"
        case .profile: return "On your profile"
        case .rankings: return "In the rankings"
        case .marketplace: return "In the Marketplace"
        case .group: return "In your Group"
        }
    }

    static func mapPlaceID(_ e: GameEngine, companyID: Int) -> String? {
        e.state.premises(ofBusiness: companyID).building.map { (ref: AssetRef) -> String in PropertyThing.placeID(ref) }
    }

    func detail(_ standing: CompanyTradeStanding?) -> String {
        switch self {
        case .map: return "Your places in the city"
        case .profile: return "With your other companies"
        case .rankings: return standing?.line ?? "Against other players"
        case .marketplace: return "When you sell or buy"
        case .group: return "Block in your colour"
        }
    }

    var link: String {
        switch self {
        case .map: return "Map"
        case .profile: return "Profile"
        case .rankings: return "Rankings"
        case .marketplace: return "Market"
        case .group: return "Group"
        }
    }

    @MainActor func open(in store: GameStore, companyID: Int) {
        switch self {
        case .map:
            if let e = store.engine, let place = Self.mapPlaceID(e, companyID: companyID) {
                store.showOnMap(offerID: place)
            } else {
                store.selectTab(.build, resetRoot: true)
            }
        case .profile: store.openApp(.profile, above: true)
        case .rankings: store.openApp(.rankings, tab: .board, above: true)
        case .marketplace: store.openApp(.marketplace, above: true)
        case .group: store.selectTab(.group, resetRoot: true)
        }
    }
}

struct CompanyHeroPicture: View {
    var company: Company
    var look: BusinessLook
    var neighbours: [Int] = []

    @Environment(GameStore.self) var store

    private static let height: CGFloat = 240
    private static let sideHeight: CGFloat = 176

    var body: some View {
        if let own = shape(company.id) {
            let sides: [ArtShape] = Array(neighbours.compactMap { (id: Int) -> ArtShape? in shape(id) }.prefix(2))
            HStack(alignment: .bottom, spacing: 0) {
                if sides.count > 0 { BuildingPicture(art: sides[0], height: Self.sideHeight) }
                BuildingPicture(art: own, height: Self.height)
                if sides.count > 1 { BuildingPicture(art: sides[1], height: Self.sideHeight) }
            }
            .frame(maxWidth: .infinity)
        } else {
            CompanyLookPicture(backdropID: look.banner, tradeID: company.type, hue: look.hue, height: Self.height)
        }
    }

    private func shape(_ id: Int) -> ArtShape? {
        let made: ArtShape?? = store.memo("lookHero.\(id)") { (e: GameEngine) -> ArtShape? in
            guard let composer = BuildingComposer.bundled, let read = e.premisesLookRead(companyID: id),
                  let base = PremisesArt.base(e, companyID: id, building: read.building, country: read.country) else { return nil }
            return PremisesArt.shape(base, shown: PremisesLookShown(look: read.look, week: e.state.week), composer: composer, month: GameCalendar.month(week: e.state.week))
        }
        return made ?? nil
    }
}

struct CompanyShowsPage: View {
    var companyID: Int
    var open: (CompanyShowPlace) -> Void

    @Environment(GameStore.self) var store
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        Group {
            if let e = store.engine, let co = e.state.company(companyID) {
                list(e, co)
                    .mbScreen(title: "Where it shows", subtitle: co.name)
            } else {
                MBEmptyState(drawing: .emptyCompanyGone, title: "This company no longer exists.", actionTitle: "Back", action: { dismiss() })
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .mbScreen(title: "Where it shows")
            }
        }
        .modifier(CompanyColours(companyID: companyID))
    }

    private func list(_ e: GameEngine, _ co: Company) -> some View {
        let look: BusinessLook = BusinessLook.of(e, co)
        let standing: CompanyTradeStanding? = e.companyTradeStanding(companyID: co.id)
        return MBScroll(lazy: false) {
            VStack(alignment: .leading, spacing: MB.Space.m) {
                CompanyHeroPicture(company: co, look: look, neighbours: e.state.companies.filter { (c: Company) -> Bool in c.status.isLive && c.id != co.id }.map { (c: Company) -> Int in c.id })
                Text("One look, everywhere").mbText(.pageTitle, color: MB.ink).accessibilityAddTraits(.isHeader)
                VStack(spacing: 0) {
                    ForEach(CompanyShowPlace.allCases) { (place: CompanyShowPlace) in
                        MBHairline()
                        Button { MBHaptics.play(.tick); open(place) } label: {
                            MBRow(title: place.title, subtitle: place.detail(standing),
                                  leading: { LogoTile(logoID: look.logo, tradeID: co.type, hue: look.hue, mark: look.mark, size: MBRowMetrics.slot) },
                                  trailing: { Text(place.link).mbText(.bodyStrong, color: MB.ink) })
                        }
                        .buttonStyle(MBRowButtonStyle())
                        .accessibilityIdentifier("company-where-" + place.id)
                    }
                }
            }
        }
    }
}
