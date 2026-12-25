import SwiftUI
import GameCore
import Businesses
import Countries
import Simulation

enum CompanyLookRoute: Hashable {
    case which, allLogos, allBanners
    case edit(BusinessTab)
    case newName(skip: Bool)
    case building(BuildingLookPart)
}

struct CompanyLookPage: View {
    @Environment(GameStore.self) var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var type
    @ObservedObject private var season = SeasonModel.shared
    @State private var companyID: Int
    @State private var route: CompanyLookRoute?

    static let makeItYours = "Make it yours"
    static let seenByAll = "Everything you change here is seen by every player."

    init(companyID: Int) { _companyID = State(initialValue: companyID) }

    var body: some View {
        Group {
            if let e = store.engine, let co = e.state.company(companyID) {
                menu(e, co)
            } else {
                MBEmptyState(drawing: .emptyCompanyGone, title: "This company no longer exists.", actionTitle: "Back", action: { dismiss() })
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .mbScreen(title: "Company look")
            }
        }
        .modifier(CompanyColours(companyID: companyID))
        .navigationDestination(item: $route) { (r: CompanyLookRoute) in destination(r) }
    }

    private func menu(_ e: GameEngine, _ co: Company) -> some View {
        let look: BusinessLook = BusinessLook.of(e, co)
        let tiles: [CompanyLookTile] = CompanyLookTile.of(e, companyID: co.id)
        let several: Bool = e.state.companies.filter { (c: Company) -> Bool in c.status.isLive }.count > 1
        return MBScroll(lazy: false) {
            VStack(alignment: .leading, spacing: MB.Space.m) {
                CompanyHeroPicture(company: co, look: look)
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(Self.makeItYours).mbText(.pageTitle, color: MB.ink).accessibilityAddTraits(.isHeader)
                    Text(Self.seenByAll).mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                }
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: MB.Space.s, alignment: .top), count: type.isAccessibilitySize ? 2 : 3),
                          spacing: MB.Space.s) {
                    ForEach(tiles) { (t: CompanyLookTile) in tile(t) }
                }
                ShareLink(item: CompanyCardShare(face: CompanyLookPreview.face(e, co, look)), preview: SharePreview("Company card")) {
                    MBRow(title: "Share the company card", chevron: true)
                }
                .buttonStyle(MBRowButtonStyle())
                .accessibilityIdentifier("company-card-share")
                MBFeedbackRow(place: "Company look")
            }
        }
        .mbScreen(title: "Company look", subtitle: co.name, pinned: {
            if several {
                Button { MBHaptics.play(.tick); route = .which } label: {
                    HStack(spacing: MB.Space.xxs) {
                        Text("Switch company").mbText(.bodyStrong, color: MB.brass)
                        MBIconView(.chevron, size: MB.Icon.s, color: MB.brass).rotationEffect(.degrees(90))
                    }
                    .frame(minHeight: MB.Space.touch)
                    .contentShape(Rectangle())
                }
                .buttonStyle(MBPressStyle())
                .accessibilityIdentifier("company-switch")
            }
        }, trailing: { MBGoldPill(id: "wardrobe") })
        .environment(\.mbFeedbackBelow, true)
    }

    private func tile(_ t: CompanyLookTile) -> some View {
        Button {
            MBHaptics.play(.tick)
            if let next = t.route { route = next } else { store.push(.companyShows(companyID), here: true) }
        } label: {
            VStack(alignment: .leading, spacing: MB.Space.xs) {
                MBIconView(t.icon, size: MB.Icon.m, color: MB.brass)
                Spacer(minLength: 0)
                Text(t.title).mbText(.name, color: MB.ink).lineLimit(2).minimumScaleFactor(0.8)
                if !t.note.isEmpty { Text(t.note).mbText(.micro, color: MB.inkSoft).lineLimit(2).minimumScaleFactor(0.8) }
            }
            .padding(MB.Space.s)
            .frame(maxWidth: .infinity, minHeight: 92, alignment: .topLeading)
            .mbCard()
            .contentShape(Rectangle())
        }
        .buttonStyle(MBScalePressStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel([t.title, t.note].filter { !$0.isEmpty }.joined(separator: ", "))
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier(t.id)
    }

    @ViewBuilder private func destination(_ r: CompanyLookRoute) -> some View {
        switch r {
        case .which:
            CompanyWhichPage(companyID: companyID) { (id: Int) in companyID = id; route = nil }
        case .edit(let part):
            CompanyLookEditPage(companyID: companyID, part: part)
        case .building(let part):
            CompanyBuildingLookPage(companyID: companyID, part: part)
        case .allLogos, .allBanners, .newName:
            EmptyView()
        }
    }
}

struct CompanyLookEditPage: View {
    var companyID: Int

    @Environment(GameStore.self) var store
    @Environment(Entitlements.self) private var ent
    @ObservedObject private var season = SeasonModel.shared
    @State private var tab: BusinessTab
    @State private var trial: BusinessLook?
    @State private var route: CompanyLookRoute?
    @State private var pending: PendingAction?
    @State private var shortOfGold = false
    @State private var showPacks = false
    @State private var shortNeed = 0
    @State private var room: CGFloat = 320

    init(companyID: Int, part: BusinessTab) {
        self.companyID = companyID
        _tab = State(initialValue: part)
    }

    private var perks: Set<String> { PlanPerks.perks(owned: ent.effective.owned) }

    var body: some View {
        Group {
            if let e = store.engine, let co = e.state.company(companyID) {
                page(e, co)
            }
        }
        .modifier(CompanyColours(companyID: companyID))
        .mbConfirm($pending)
        .goldPacksPage(isPresented: $showPacks)
        .mbSheet(isPresented: $shortOfGold, title: "Not enough gold", detent: .page) {
            ShortOfGoldCard(needed: shortNeed, onPacks: { shortOfGold = false; StorePurchase.afterPopup { showPacks = true } })
        }
        .navigationDestination(item: $route) { (r: CompanyLookRoute) in destination(r) }
        .onChange(of: tab) { _, _ in trial = nil }
    }

    private func page(_ e: GameEngine, _ co: Company) -> some View {
        let now: BusinessLook = BusinessLook.of(e, co)
        let shown: BusinessLook = trial ?? now
        let logos: [CompanyLogoItem] = CompanyLogoItem.all(e, co, worn: now.logo, perks: perks)
        let banners: [CompanyBannerItem] = CompanyBannerItem.all(e, co, worn: now.banner)
        let logo: CompanyLogoItem? = logos.first { $0.id == shown.logo }
        let banner: CompanyBannerItem? = banners.first { $0.id == shown.banner }
        let wait: Int = e.renameCooldownLeft(companyID: co.id)
        let head = CompanyLookWords.head(now: now, shown: shown, tab: tab, logo: logo, banner: banner, renameWait: wait)
        let ownsShown: Bool = tab == .logo ? shown.logo != now.logo && logo?.unlocked == true
            : tab == .banner && shown.banner != now.banner && banner?.owned == true
        let ownsSign: Bool = tab == .name && shown != now
        return MBScroll(lazy: false) {
            VStack(alignment: .leading, spacing: MB.Space.m) {
                if head.title != CompanyLookWords.seen && head.title != CompanyLookWords.sign {
                    VStack(alignment: .leading, spacing: MB.Space.xxs) {
                        Text(head.title).mbText(.pageTitle, color: MB.ink).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
                        if !head.detail.isEmpty {
                            Text(head.detail).mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                if tab != .name {
                    CompanyCardFace(face: CompanyLookPreview.face(e, co, shown), width: min(room, 420))
                        .frame(maxWidth: .infinity)
                        .accessibilityIdentifier("wardrobe-business-preview")
                    CompanyLookPreview(company: co, look: shown)
                }
                MBSegmented(selection: $tab, items: BusinessTab.allCases, title: { (t: BusinessTab) -> String in t.title }, style: .tabs, label: "Business look",
                            identifier: { (t: BusinessTab) -> String in t.identifier })
                    .editorTabSize()
                switch tab {
                case .logo: logoPart(co, now, shown, logos)
                case .banner: bannerPart(co, now, shown, banners)
                case .name: namePart(e, co, now, shown, wait)
                }
            }
            .frame(maxWidth: .infinity)
            .onGeometryChange(for: CGFloat.self) { (g: GeometryProxy) -> CGFloat in g.size.width } action: { (w: CGFloat) in room = w }
        }
        .mbScreen(title: tab == .name ? "Name and sign" : tab.title, subtitle: co.name, trailing: {
            if ownsShown || ownsSign {
                Button("Use it") { commit(co, now, shown) }
                    .buttonStyle(MBQuietButtonStyle(textOnly: true))
                    .accessibilityIdentifier(ownsSign ? "company-sign-use" : "company-look-use")
            } else {
                MBGoldPill(id: "wardrobe")
            }
        })
    }

    private func heading(_ title: String, _ detail: String, _ link: String, _ identifier: String, _ open: @escaping () -> Void) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: MB.Space.s) {
            Text(title).mbText(.name, color: MB.ink).accessibilityAddTraits(.isHeader)
            Text(detail).mbText(.caption, color: MB.inkSoft)
            Spacer(minLength: MB.Space.s)
            Button(link) { MBHaptics.play(.tick); open() }
                .buttonStyle(MBQuietButtonStyle(textOnly: true))
                .accessibilityIdentifier(identifier)
        }
    }

    @ViewBuilder private func logoPart(_ co: Company, _ now: BusinessLook, _ shown: BusinessLook, _ logos: [CompanyLogoItem]) -> some View {
        heading("Your logos", "\(logos.filter { !$0.unlocked }.count) more to win", "All \(logos.count)", "company-all-logos") { route = .allLogos }
        ScrollView(.horizontal) {
            LazyHStack(alignment: .top, spacing: MB.Space.s) {
                ForEach(logos) { (item: CompanyLogoItem) in
                    CompanyLogoTile(item: item, tradeID: co.type, on: item.id == shown.logo) { attempt(shown.picking("logo." + item.id), now) }
                }
            }
            .padding(.vertical, MB.Space.xxs)
        }
        .scrollIndicators(.hidden)
        if let item = logos.first(where: { $0.id == shown.logo }), shown.logo != now.logo, !item.unlocked {
            switch item.source {
            case .box: main("See the box", "company-look-box") { store.openStore() }
            case .plan: main("See the plan", "company-look-plan") { store.openStore() }
            default: EmptyView()
            }
        }
    }

    @ViewBuilder private func bannerPart(_ co: Company, _ now: BusinessLook, _ shown: BusinessLook, _ banners: [CompanyBannerItem]) -> some View {
        heading("Your banners", "\(banners.filter { !$0.owned }.count) to buy or win", "See all", "company-all-banners") { route = .allBanners }
        ScrollView(.horizontal) {
            LazyHStack(alignment: .top, spacing: MB.Space.s) {
                ForEach(banners) { (item: CompanyBannerItem) in
                    CompanyBannerTile(item: item, tradeID: co.type, on: item.id == shown.banner, width: 116) { attempt(shown.picking("banner." + item.id), now) }
                }
            }
            .padding(.vertical, MB.Space.xxs)
        }
        .scrollIndicators(.hidden)
        if let item = banners.first(where: { $0.id == shown.banner }), shown.banner != now.banner, !item.owned {
            if let price = item.price {
                main("Buy for " + StoreText.gold(price), "company-look-buy") { buy(item.id, co, now, shown) }
            } else {
                main("See the Store", "company-look-box") { store.openStore() }
            }
        }
    }

    @ViewBuilder private func namePart(_ e: GameEngine, _ co: Company, _ now: BusinessLook, _ shown: BusinessLook, _ wait: Int) -> some View {
        VStack(spacing: 0) {
            CompanyPageHero(engine: e, company: co)
            CompanySign(name: co.name, logoID: shown.logo, tradeID: co.type, hue: shown.banner, mark: "", style: shown.sign, lettering: shown.lettering)
                .padding(.top, -MB.Space.xxl)
        }
        let cost: String = e.currency(for: co).amount(e.renameCost(companyID: co.id))
        Button { MBHaptics.play(.tick); route = .newName(skip: wait > 0) } label: {
            MBRow(title: wait > 0 ? "Skip the wait" : "Change the name",
                  subtitle: wait > 0 ? "A new name still costs \(cost)." : "\(cost). Then you wait \(GameEngine.renameCooldownWeeks) weeks.",
                  chevron: wait == 0) {
                if wait > 0 {
                    HStack(spacing: MB.Space.xxs) {
                        MBCoin(size: 18)
                        Text("\(CompanyRenameHost.skipPrice)").mbText(.bodyStrong, color: MB.brass)
                    }
                }
            }
        }
        .buttonStyle(MBRowButtonStyle())
        .accessibilityIdentifier("company-rename")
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
        main("Save the sign", "company-look-use") { commit(co, now, shown) }
            .disabled(shown == now)
    }

    private func main(_ title: String, _ identifier: String, _ run: @escaping () -> Void) -> some View {
        Button(title, action: run)
            .buttonStyle(MBPrimaryButtonStyle(size: .large))
            .frame(maxWidth: .infinity)
            .accessibilityIdentifier(identifier)
    }

    private func attempt(_ next: BusinessLook, _ now: BusinessLook) {
        MBHaptics.play(.select)
        withAnimation(MBMotion.enter) { trial = next == now ? nil : next }
    }

    private func buy(_ id: String, _ co: Company, _ now: BusinessLook, _ look: BusinessLook) {
        guard let cosmetic = GoldCosmetics.cosmetic(id) else { return }
        StorePurchase.ask(.cosmetic(cosmetic), pending: $pending, priceShown: true, onShort: { (price: Int) in shortNeed = price; shortOfGold = true }, then: { (done: Bool) in
            if done { commit(co, now, look) }
        })
    }

    private func commit(_ co: Company, _ now: BusinessLook, _ look: BusinessLook) {
        let id: Int = co.id
        let owned: Set<String> = perks
        let apply: () -> Void = {
            MBHaptics.play(.stamp)
            MBSound.play(.stamp)
            _ = store.act { (g: inout GameEngine) -> Void in look.save(over: now, companyID: id, perks: owned, to: &g) }
            trial = nil
        }
        if look.logo != now.logo, let other = store.engine?.companyUsingLogo(look.logo, besides: id)?.name {
            pending = PendingAction(title: "Move it here?", message: (LogoCatalogue.logo(look.logo)?.name ?? "This logo") + " is on " + other + ". It gets another logo.",
                                    button: "Move", alwaysAsk: true, run: apply)
        } else {
            apply()
        }
    }

    @ViewBuilder private func destination(_ r: CompanyLookRoute) -> some View {
        switch r {
        case .allLogos:
            CompanyAllLogosPage(companyID: companyID, perks: perks) { (id: String) in pick("logo." + id, .logo) }
        case .allBanners:
            CompanyAllBannersPage(companyID: companyID) { (id: String) in pick("banner." + id, .banner) }
        case .newName(let skip):
            CompanyNewNamePage(companyID: companyID, skip: skip)
        case .which, .edit, .building:
            EmptyView()
        }
    }

    private func pick(_ itemID: String, _ wanted: BusinessTab) {
        route = nil
        guard let e = store.engine, let co = e.state.company(companyID) else { return }
        let now: BusinessLook = BusinessLook.of(e, co)
        tab = wanted
        Task { @MainActor in attempt(now.picking(itemID), now) }
    }
}
