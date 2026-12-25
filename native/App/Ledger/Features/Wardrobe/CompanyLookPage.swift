import SwiftUI
import GameCore
import Businesses
import Countries
import Simulation

enum CompanyLookRoute: Hashable {
    case which, allLogos, allBanners, more, lettering
    case newName(skip: Bool)
    case building(BuildingLookPart)
}

struct CompanyLookPage: View {
    @Environment(GameStore.self) var store
    @Environment(Entitlements.self) private var ent
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var season = SeasonModel.shared
    @State private var companyID: Int
    @State private var tab: BusinessTab = .logo
    @State private var trial: BusinessLook?
    @State private var route: CompanyLookRoute?
    @State private var pending: PendingAction?
    @State private var shortOfGold = false
    @State private var showPacks = false
    @State private var shortNeed = 0
    @State private var room: CGFloat = 320

    init(companyID: Int) { _companyID = State(initialValue: companyID) }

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
        let logo: CompanyLogoItem? = logos.first { $0.id == shown.logo }
        let banner: CompanyBannerItem? = banners.first { $0.id == shown.banner }
        let wait: Int = e.renameCooldownLeft(companyID: co.id)
        let head = CompanyLookWords.head(now: now, shown: shown, tab: tab, logo: logo, banner: banner, renameWait: wait)
        return MBScroll(lazy: false) {
            VStack(alignment: .leading, spacing: MB.Space.m) {
                if e.state.companies.filter({ $0.status.isLive }).count > 1 {
                    Button("Switch company") { MBHaptics.play(.tick); route = .which }
                        .buttonStyle(MBQuietButtonStyle(textOnly: true))
                        .frame(maxWidth: .infinity)
                        .accessibilityIdentifier("company-switch")
                }
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(head.title).mbText(.pageTitle, color: MB.ink).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
                    if !head.detail.isEmpty {
                        Text(head.detail).mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                    }
                }
                CompanyCardFace(face: CompanyLookPreview.face(e, co, shown), width: min(room, 420))
                    .frame(maxWidth: .infinity)
                    .accessibilityIdentifier("wardrobe-business-preview")
                MBSegmented(selection: $tab, items: BusinessTab.allCases, title: { (t: BusinessTab) -> String in t.title }, style: .tabs, label: "Business look",
                            identifier: { (t: BusinessTab) -> String in t.identifier })
                    .editorTabSize()
                switch tab {
                case .logo: logoPart(co, now, shown, logos)
                case .banner: bannerPart(co, now, shown, banners)
                case .name: namePart(e, co, now, shown, wait)
                }
                Button { MBHaptics.play(.tick); route = .more } label: {
                    MBRow(title: "More", subtitle: "Walls, lettering, where it shows, share", chevron: true)
                }
                .buttonStyle(MBRowButtonStyle())
                .accessibilityIdentifier("company-more")
            }
            .frame(maxWidth: .infinity)
            .onGeometryChange(for: CGFloat.self) { (g: GeometryProxy) -> CGFloat in g.size.width } action: { (w: CGFloat) in room = w }
        }
        .mbScreen(title: "Company look", trailing: { MBGoldPill(id: "wardrobe") })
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
        if let item = logos.first(where: { $0.id == shown.logo }), shown.logo != now.logo {
            if item.unlocked {
                main("Use it", "company-look-use") { commit(co, now, shown) }
            } else if item.source != .free {
                switch item.source {
                case .box: main("See the box", "company-look-box") { store.openStore() }
                case .plan: main("See the plan", "company-look-plan") { store.openStore() }
                default: EmptyView()
                }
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
        if let item = banners.first(where: { $0.id == shown.banner }), shown.banner != now.banner {
            if item.owned {
                main("Use it", "company-look-use") { commit(co, now, shown) }
            } else if let price = item.price {
                main("Buy for " + StoreText.gold(price), "company-look-buy") { buy(item.id, co, now, shown) }
            } else {
                main("See the Store", "company-look-box") { store.openStore() }
            }
        }
    }

    @ViewBuilder private func namePart(_ e: GameEngine, _ co: Company, _ now: BusinessLook, _ shown: BusinessLook, _ wait: Int) -> some View {
        CompanyHeroPicture(company: co, look: shown)
        CompanySign(name: co.name, logoID: shown.logo, tradeID: co.type, hue: shown.banner, mark: "", style: shown.sign, lettering: shown.lettering)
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
        Text("Kind of sign").mbText(.name, color: MB.ink)
        MBSegmented(selection: Binding<SignStyle>(get: { shown.sign }, set: { (v: SignStyle) in var next: BusinessLook = shown; next.sign = v; attempt(next, now) }),
                    items: SignStyle.allCases, title: { (s: SignStyle) -> String in s.rawValue.capitalized }, style: .tabs, label: "Kind of sign",
                    identifier: { (s: SignStyle) -> String in "company-sign-" + s.rawValue })
            .editorTabSize()
        if shown != now {
            main("Use it", "company-look-use") { commit(co, now, shown) }
        }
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
        case .which:
            CompanyWhichPage(companyID: companyID) { (id: Int) in companyID = id; trial = nil; route = nil }
        case .allLogos:
            CompanyAllLogosPage(companyID: companyID, perks: perks) { (id: String) in pick("logo." + id, .logo) }
        case .allBanners:
            CompanyAllBannersPage(companyID: companyID) { (id: String) in pick("banner." + id, .banner) }
        case .more:
            CompanyLookMorePage(companyID: companyID) { (next: CompanyLookRoute?) in
                if let next {
                    route = next
                } else {
                    route = nil
                    store.push(.companyShows(companyID), here: true)
                }
            }
        case .lettering:
            CompanyLetteringPage(companyID: companyID)
        case .newName(let skip):
            CompanyNewNamePage(companyID: companyID, skip: skip)
        case .building(let part):
            CompanyBuildingLookPage(companyID: companyID, part: part)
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
