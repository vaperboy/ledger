import SwiftUI
import GameCore
import Businesses
import Countries
import Simulation

enum CompanyLookRoute: Hashable {
    case allLogos, allBanners
    case edit(BusinessTab)
    case newName
    case building(BuildingLookPart)
}

struct CompanyLookPage: View {
    var companyID: Int

    @Environment(GameStore.self) var store
    @Environment(\.dismiss) private var dismiss
    @Environment(Entitlements.self) private var ent
    @ObservedObject private var season = SeasonModel.shared
    @State private var tab: BusinessTab = .logo
    @State private var trial: BusinessLook?
    @State private var route: CompanyLookRoute?
    @State private var pending: PendingAction?
    @State private var shortOfGold = false
    @State private var showPacks = false
    @State private var shortNeed = 0
    @State private var room: CGFloat = 320

    private var perks: Set<String> { PlanPerks.perks(owned: ent.effective.owned) }

    var body: some View {
        Group {
            if let e = store.engine, let co = e.state.company(companyID) {
                page(e, co)
            } else {
                MBEmptyState(drawing: .emptyCompanyGone, title: "This company no longer exists.", actionTitle: "Back", action: { dismiss() })
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .mbScreen(title: "Company look")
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
        let wait: Int = e.renameCooldownLeft(companyID: co.id)
        let head = CompanyLookWords.head(now: now, shown: shown, tab: tab, logo: logos.first { $0.id == shown.logo },
                                         banner: banners.first { $0.id == shown.banner }, renameWait: wait)
        let trying: Bool = tab == .logo ? shown.logo != now.logo : tab == .banner ? shown.banner != now.banner : shown != now
        return MBScroll(lazy: false) {
            VStack(alignment: .leading, spacing: MB.Space.m) {
                if tab == .name {
                    if !trying { headline(head) }
                    signPicture(e, co, shown)
                } else {
                    CompanyCardFace(face: CompanyLookPreview.face(e, co, shown), width: min(room, 420))
                        .frame(maxWidth: .infinity)
                        .accessibilityIdentifier("wardrobe-business-preview")
                }
                if trying { tryingBar(head, co, now, shown, logos, banners) }
                CompanyPartsBar(parts: BusinessTab.allCases.map { (t: BusinessTab) -> (id: String, title: String) in (t.identifier, t.title) },
                                selected: tab.identifier, identifier: { (id: String) -> String in id }, follow: MBPageProgress.channel(BusinessTab.self)) { (id: String) in
                    if let t = BusinessTab.allCases.first(where: { (t: BusinessTab) -> Bool in t.identifier == id }) { withAnimation(MBMotion.pill) { tab = t } }
                }
                .editorTabSize()
                MBTabPages(items: BusinessTab.allCases, selection: $tab, spacing: MB.Space.m) { (t: BusinessTab) in
                    switch t {
                    case .logo: logoPart(co, now, shown, logos)
                    case .banner: bannerPart(co, now, shown, banners)
                    case .name: namePart(e, co, now, shown, wait)
                    }
                }
                otherRows(e, co, shown)
            }
            .frame(maxWidth: .infinity)
            .onGeometryChange(for: CGFloat.self) { (g: GeometryProxy) -> CGFloat in g.size.width } action: { (w: CGFloat) in room = w }
        }
        .mbScreen(title: "Company look", subtitle: co.name, pinned: {
            HStack {
                Spacer(minLength: 0)
                MBGoldPill(id: "wardrobe")
            }
            .padding(.horizontal, MB.Space.page)
        }, trailing: { EmptyView() })
    }

    private func headline(_ head: (title: String, detail: String)) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xxs) {
            Text(head.title).mbText(.pageTitle, color: MB.ink).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
            if !head.detail.isEmpty {
                Text(head.detail).mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func tryingBar(_ head: (title: String, detail: String), _ co: Company, _ now: BusinessLook, _ shown: BusinessLook,
                           _ logos: [CompanyLogoItem], _ banners: [CompanyBannerItem]) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: MB.Space.m) {
                headWords(head)
                tryingButton(co, now, shown, logos, banners)
            }
            VStack(alignment: .leading, spacing: MB.Space.s) {
                headWords(head)
                tryingButton(co, now, shown, logos, banners)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
        .accessibilityIdentifier("company-look-trying")
    }

    private func headWords(_ head: (title: String, detail: String)) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xxs) {
            Text(head.title).mbText(.bodyStrong, color: MB.ink).fixedSize(horizontal: false, vertical: true)
            if !head.detail.isEmpty {
                Text(head.detail).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder private func tryingButton(_ co: Company, _ now: BusinessLook, _ shown: BusinessLook,
                                           _ logos: [CompanyLogoItem], _ banners: [CompanyBannerItem]) -> some View {
        switch tab {
        case .logo:
            if let item = logos.first(where: { $0.id == shown.logo }) {
                if item.unlocked {
                    barButton("Use it", "company-look-use") { commit(co, now, shown) }
                } else {
                    switch item.source {
                    case .box: barButton("See the box", "company-look-box") { store.openStore() }
                    case .plan: barButton("See the plan", "company-look-plan") { store.openStore() }
                    default: EmptyView()
                    }
                }
            }
        case .banner:
            if let item = banners.first(where: { $0.id == shown.banner }) {
                if item.owned {
                    barButton("Use it", "company-look-use") { commit(co, now, shown) }
                } else if let price = item.price {
                    barButton("Buy for " + StoreText.gold(price), "company-look-buy") { buy(item.id, co, now, shown) }
                } else {
                    barButton("See the Store", "company-look-box") { store.openStore() }
                }
            }
        case .name:
            barButton("Use it", "company-sign-use") { commit(co, now, shown) }
        }
    }

    private func barButton(_ title: String, _ identifier: String, _ run: @escaping () -> Void) -> some View {
        Button(title, action: run)
            .buttonStyle(MBPrimaryButtonStyle(size: .regular))
            .fixedSize()
            .accessibilityIdentifier(identifier)
    }

    private func heading(_ title: String, _ link: String, _ identifier: String, _ open: @escaping () -> Void) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: MB.Space.s) {
            Text(title).mbText(.name, color: MB.ink).accessibilityAddTraits(.isHeader)
            Spacer(minLength: MB.Space.s)
            Button(link) { MBHaptics.play(.tick); open() }
                .buttonStyle(MBQuietButtonStyle(textOnly: true))
                .accessibilityIdentifier(identifier)
        }
    }

    @ViewBuilder private func logoPart(_ co: Company, _ now: BusinessLook, _ shown: BusinessLook, _ logos: [CompanyLogoItem]) -> some View {
        heading("Your logos", "All \(logos.count)", "company-all-logos") { route = .allLogos }
        ScrollView(.horizontal) {
            LazyHStack(alignment: .top, spacing: MB.Space.s) {
                ForEach(logos) { (item: CompanyLogoItem) in
                    CompanyLogoTile(item: item, tradeID: co.type, on: item.id == shown.logo) { attempt(shown.picking("logo." + item.id), now) }
                }
            }
            .padding(.vertical, MB.Space.xxs)
            .padding(.horizontal, MB.Space.xxs)
        }
        .scrollIndicators(.hidden)
        moreToWin(co, logos.filter { !$0.unlocked })
    }

    @ViewBuilder private func moreToWin(_ co: Company, _ locked: [CompanyLogoItem]) -> some View {
        if !locked.isEmpty {
            MBHairline()
            Button { MBHaptics.play(.tick); route = .allLogos } label: {
                HStack(spacing: MB.Space.m) {
                    HStack(spacing: MB.Space.xxs) {
                        ForEach(locked.prefix(3)) { (item: CompanyLogoItem) in
                            LogoTile(logoID: item.id, tradeID: co.type, hue: "", mark: "", size: MB.Space.xl)
                        }
                    }
                    .fixedSize()
                    VStack(alignment: .leading, spacing: MB.Space.xxs) {
                        Text("\(locked.count) more to win").mbText(.name, color: MB.ink)
                        Text(CompanyLookWords.waysToWin(locked.map(\.source))).mbText(.caption, color: MB.inkSoft)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    MBIconView(.chevron, size: MB.Icon.s, color: MB.inkFaint)
                }
                .padding(.vertical, MB.Space.m)
                .frame(minHeight: MB.Space.row)
                .contentShape(Rectangle())
            }
            .buttonStyle(MBRowButtonStyle())
            .accessibilityIdentifier("company-more-to-win")
        }
    }

    @ViewBuilder private func bannerPart(_ co: Company, _ now: BusinessLook, _ shown: BusinessLook, _ banners: [CompanyBannerItem]) -> some View {
        heading("Your banners", "All \(banners.filter { !$0.id.isEmpty }.count)", "company-all-banners") { route = .allBanners }
        ScrollView(.horizontal) {
            LazyHStack(alignment: .top, spacing: MB.Space.s) {
                ForEach(banners) { (item: CompanyBannerItem) in
                    CompanyBannerTile(item: item, tradeID: co.type, on: item.id == shown.banner, width: 116) { attempt(shown.picking("banner." + item.id), now) }
                }
            }
            .padding(.vertical, MB.Space.xxs)
            .padding(.horizontal, MB.Space.xxs)
        }
        .scrollIndicators(.hidden)
        Text(CompanyLookWords.colours).mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
    }

    private func signPicture(_ e: GameEngine, _ co: Company, _ look: BusinessLook) -> some View {
        VStack(spacing: 0) {
            CompanyPageHero(engine: e, company: co)
            CompanySign(name: co.name, logoID: look.logo, tradeID: co.type, hue: look.banner, mark: "", style: look.sign, lettering: look.lettering)
                .padding(.top, -MB.Space.xxl)
        }
    }

    @ViewBuilder private func namePart(_ e: GameEngine, _ co: Company, _ now: BusinessLook, _ shown: BusinessLook, _ wait: Int) -> some View {
        let cost: String = e.currency(for: co).amount(e.renameCost(companyID: co.id))
        Button { MBHaptics.play(.tick); route = .newName } label: {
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
        Text("Kind of sign").mbText(.name, color: MB.ink).accessibilityAddTraits(.isHeader)
        HStack(alignment: .top, spacing: MB.Space.s) {
            ForEach(SignStyle.allCases, id: \.self) { (style: SignStyle) in
                CompanySignKindTile(name: co.name, look: shown, style: style, tradeID: co.type, on: shown.sign == style) {
                    var next: BusinessLook = shown
                    next.sign = style
                    attempt(next, now)
                }
            }
        }
        Text("Lettering").mbText(.name, color: MB.ink).accessibilityAddTraits(.isHeader)
        MBSegmented(selection: Binding<SignLettering>(get: { shown.lettering }, set: { (v: SignLettering) in var next: BusinessLook = shown; next.lettering = v; attempt(next, now) }),
                    items: SignLettering.allCases, title: { (l: SignLettering) -> String in l.rawValue.capitalized }, style: .tabs, label: "Lettering",
                    identifier: { (l: SignLettering) -> String in "company-lettering-" + l.rawValue })
            .editorTabSize()
        Button { commit(co, now, shown) } label: { Text("Save the sign").frame(maxWidth: .infinity) }
            .buttonStyle(MBPrimaryButtonStyle(size: .large))
            .disabled(shown == now)
            .accessibilityIdentifier("company-look-use")
    }

    @ViewBuilder private func otherRows(_ e: GameEngine, _ co: Company, _ look: BusinessLook) -> some View {
        let building: [CompanyLookTile] = CompanyLookTile.of(e, companyID: co.id).filter { (t: CompanyLookTile) -> Bool in
            if case .building = t.route { return true }
            return false
        }
        if !building.isEmpty {
            MBRowStack {
                ForEach(building) { (t: CompanyLookTile) in
                    Button { MBHaptics.play(.tick); route = t.route } label: {
                        MBRow(title: t.title, subtitle: t.note.isEmpty ? nil : t.note, chevron: true,
                              leading: { MBIconView(t.icon, size: MB.Icon.m, color: MB.brass) }, trailing: { EmptyView() })
                    }
                    .buttonStyle(MBRowButtonStyle())
                    .accessibilityIdentifier(t.id)
                }
            }
        }
        if LaterFeatures.offers(.companyShowcase) {
            MBRowStack {
                Button { MBHaptics.play(.tick); store.push(.companyShows(companyID), here: true) } label: {
                    MBRow(title: "Where seen", chevron: true)
                }
                .buttonStyle(MBRowButtonStyle())
                .accessibilityIdentifier("company-where")
                ShareLink(item: CompanyCardShare(face: CompanyLookPreview.face(e, co, look)), preview: SharePreview("Company card")) {
                    MBRow(title: "Share the company card", chevron: true)
                }
                .buttonStyle(MBRowButtonStyle())
                .accessibilityIdentifier("company-card-share")
            }
        }
    }

    private func attempt(_ next: BusinessLook, _ now: BusinessLook) {
        MBHaptics.play(.select)
        withAnimation(MBMotion.enter) { trial = next == now ? nil : next }
    }

    private func buy(_ id: String, _ co: Company, _ now: BusinessLook, _ look: BusinessLook) {
        guard let good = StorePrices().good(id) else { return }
        StorePurchase.ask(good, pending: $pending, priceShown: true, onShort: { (price: Int) in shortNeed = price; shortOfGold = true }, then: { (done: Bool) in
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
        case .newName:
            CompanyNamePage(companyID: companyID)
        case .building(let part):
            CompanyBuildingLookPage(companyID: companyID, part: part)
        case .edit:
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
