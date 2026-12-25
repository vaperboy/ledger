import SwiftUI
import GameCore
import Businesses
import Countries
import Simulation

struct CompanyLogoTile: View {
    var item: CompanyLogoItem
    var tradeID: String
    var on: Bool
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: MB.Space.xxs) {
                LogoTile(logoID: item.id, tradeID: tradeID, hue: "", mark: "", size: 72)
                    .overlay(RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous).strokeBorder(on ? MB.brass : .clear, lineWidth: MB.Stroke.icon))
                    .overlay(alignment: .topTrailing) {
                        if item.worn { LookTick().padding(MB.Space.xxs) }
                        if !item.unlocked {
                            MBIconView(.lock, size: MB.Icon.s, color: MB.ink)
                                .padding(MB.Space.xxs)
                                .background(Circle().fill(MBInk(MB.ground)))
                        }
                    }
                Text(item.name).mbText(.caption, color: MB.ink).lineLimit(1).minimumScaleFactor(0.7)
                Text(item.tileLine).mbText(.micro, color: MB.inkSoft).lineLimit(1).minimumScaleFactor(0.7)
            }
            .frame(width: 80)
            .contentShape(Rectangle())
        }
        .buttonStyle(MBScalePressStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel([item.name, item.label].filter { !$0.isEmpty }.joined(separator: ", "))
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier("company-logo-" + item.id)
    }
}

struct CompanyBannerTile: View {
    var item: CompanyBannerItem
    var tradeID: String
    var on: Bool
    var width: CGFloat
    var action: () -> Void

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: MB.Radius.slot, style: .continuous)
        Button(action: action) {
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                CompanyBackdrop(backdropID: item.id, tradeID: tradeID, still: true)
                    .frame(width: width, height: width * 0.62)
                    .clipShape(shape)
                    .overlay(shape.strokeBorder(on ? MB.brass : .clear, lineWidth: MB.Stroke.icon))
                    .overlay(alignment: .topTrailing) {
                        if item.worn { LookTick().padding(MB.Space.xxs) }
                    }
                Text(item.title).mbText(.caption, color: MB.ink).lineLimit(2).minimumScaleFactor(0.8).multilineTextAlignment(.leading)
                if item.id.isEmpty {
                    Text("Your own rooms").mbText(.micro, color: MB.inkSoft).lineLimit(1).minimumScaleFactor(0.8)
                } else if !item.label.isEmpty {
                    Text(item.label).mbText(.micro, color: MB.inkSoft).lineLimit(1).minimumScaleFactor(0.8)
                }
            }
            .frame(width: width, alignment: .topLeading)
            .contentShape(Rectangle())
        }
        .buttonStyle(MBScalePressStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel([item.title, item.label].filter { !$0.isEmpty }.joined(separator: ", "))
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier("company-banner-" + (item.id.isEmpty ? "none" : item.id))
    }
}

struct CompanyWhichPage: View {
    var companyID: Int
    var choose: (Int) -> Void

    @Environment(GameStore.self) var store

    var body: some View {
        MBScroll(lazy: false) {
            VStack(alignment: .leading, spacing: MB.Space.m) {
                Text("Pick the one you want to dress.").mbText(.body, color: MB.inkSoft)
                if let e = store.engine {
                    ForEach(e.state.companies.filter { (c: Company) -> Bool in c.status.isLive }) { (c: Company) in
                        Button { MBHaptics.play(.select); choose(c.id) } label: {
                            CompanyCardFace(face: CompanyLookPreview.face(e, c, BusinessLook.of(e, c)), width: 300)
                                .overlay(RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous).strokeBorder(c.id == companyID ? MB.brass : .clear, lineWidth: MB.Stroke.icon))
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(MBScalePressStyle(scale: 0.98))
                        .accessibilityAddTraits(c.id == companyID ? .isSelected : [])
                        .accessibilityIdentifier("company-which-\(c.id)")
                    }
                }
                Text("Looking for something else?").mbText(.name, color: MB.ink).accessibilityAddTraits(.isHeader)
                VStack(spacing: 0) {
                    Button { MBHaptics.play(.tick); store.push(.customise, here: true) } label: {
                        MBRow(title: "My look", subtitle: "Clothes, name, bank card, background", chevron: true)
                    }
                    .buttonStyle(MBRowButtonStyle())
                    .accessibilityIdentifier("company-which-mylook")
                    MBHairline()
                    Button { MBHaptics.play(.tick); store.openApp(.settings, above: true) } label: {
                        MBRow(title: "Settings", subtitle: "Sound and vibration", chevron: true)
                    }
                    .buttonStyle(MBRowButtonStyle())
                    .accessibilityIdentifier("company-which-settings")
                }
            }
        }
        .mbScreen(title: "Which company?")
        .modifier(CompanyColours(companyID: companyID))
    }
}

struct CompanyAllLogosPage: View {
    var companyID: Int
    var perks: Set<String>
    var choose: (String) -> Void

    @Environment(GameStore.self) var store
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        MBScroll(lazy: false) {
            if let e = store.engine, let co = e.state.company(companyID) {
                let items: [CompanyLogoItem] = CompanyLogoItem.all(e, co, worn: e.companyLogoID(companyID: co.id), perks: perks)
                let mine: [CompanyLogoItem] = items.filter(\.unlocked)
                let rest: [CompanyLogoItem] = items.filter { !$0.unlocked }
                VStack(alignment: .leading, spacing: MB.Space.m) {
                    Text("\(mine.count) of \(items.count) are yours.").mbText(.pageTitle, color: MB.ink).accessibilityAddTraits(.isHeader)
                    Text("Tap one to try it on.").mbText(.body, color: MB.inkSoft)
                    group("Yours \(mine.count)", mine, co)
                    if !rest.isEmpty {
                        MBHairline()
                        group("To win \(rest.count)", rest, co)
                    }
                }
            }
        }
        .mbScreen(title: "All logos")
        .modifier(CompanyColours(companyID: companyID))
    }

    private func group(_ title: String, _ items: [CompanyLogoItem], _ co: Company) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text(title).mbText(.name, color: MB.ink).accessibilityAddTraits(.isHeader)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: MB.Space.s), count: type.isAccessibilitySize ? 3 : 4), spacing: MB.Space.m) {
                ForEach(items) { (item: CompanyLogoItem) in
                    CompanyLogoTile(item: item, tradeID: co.type, on: item.worn) { MBHaptics.play(.select); choose(item.id) }
                }
            }
        }
    }
}

struct CompanyAllBannersPage: View {
    var companyID: Int
    var choose: (String) -> Void

    @Environment(GameStore.self) var store
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        MBScroll(lazy: false) {
            if let e = store.engine, let co = e.state.company(companyID) {
                let items: [CompanyBannerItem] = CompanyBannerItem.all(e, co, worn: BusinessLook.of(e, co).banner)
                let banners: [CompanyBannerItem] = items.filter { !$0.id.isEmpty }
                let mine: [CompanyBannerItem] = items.filter(\.owned)
                let rest: [CompanyBannerItem] = items.filter { !$0.owned }
                VStack(alignment: .leading, spacing: MB.Space.m) {
                    Text("\(banners.filter(\.owned).count) of \(banners.count) are yours.").mbText(.pageTitle, color: MB.ink).accessibilityAddTraits(.isHeader)
                    Text("The page takes its colours from the banner.").mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                    group("Yours", mine, co)
                    if !rest.isEmpty {
                        MBHairline()
                        group("To buy or win \(rest.count)", rest, co)
                    }
                }
            }
        }
        .mbScreen(title: "All banners")
        .modifier(CompanyColours(companyID: companyID))
    }

    private func group(_ title: String, _ items: [CompanyBannerItem], _ co: Company) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text(title).mbText(.name, color: MB.ink).accessibilityAddTraits(.isHeader)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: MB.Space.s, alignment: .top), count: type.isAccessibilitySize ? 2 : 3), spacing: MB.Space.m) {
                ForEach(items) { (item: CompanyBannerItem) in
                    CompanyBannerTile(item: item, tradeID: co.type, on: item.worn, width: type.isAccessibilitySize ? 140 : 100) { MBHaptics.play(.select); choose(item.id) }
                }
            }
        }
    }
}

struct CompanyNewNamePage: View {
    var companyID: Int
    var skip: Bool

    @Environment(GameStore.self) var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var type
    @State private var name = ""
    @State private var pending: PendingAction?
    @State private var shortOfGold = false
    @State private var showPacks = false
    @State private var shortNeed = 0

    var body: some View {
        MBScroll(lazy: false) {
            if let e = store.engine, let co = e.state.company(companyID) {
                content(e, co)
            }
        }
        .mbScreen(title: "New name")
        .modifier(CompanyColours(companyID: companyID))
        .mbConfirm($pending)
        .goldPacksPage(isPresented: $showPacks)
        .mbSheet(isPresented: $shortOfGold, title: "Not enough gold", detent: .page) {
            ShortOfGoldCard(needed: shortNeed, onPacks: { shortOfGold = false; StorePurchase.afterPopup { showPacks = true } })
        }
    }

    private func content(_ e: GameEngine, _ co: Company) -> some View {
        let cur: Currency = e.currency(for: co)
        let cost: String = cur.amount(e.renameCost(companyID: co.id))
        let look: BusinessLook = BusinessLook.of(e, co)
        let clean: String = name.trimmingCharacters(in: .whitespaces)
        let wait: Int = e.renameCooldownLeft(companyID: co.id)
        let layout: AnyLayout = type.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: MB.Space.s))
                                                        : AnyLayout(HStackLayout(alignment: .top, spacing: MB.Space.s))
        return VStack(alignment: .leading, spacing: MB.Space.m) {
            Text("Change the name?").mbText(.pageTitle, color: MB.ink).accessibilityAddTraits(.isHeader)
            Text("You pay from your own money. You have \(cur.amount(e.state.cash)).").mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            if wait > 0 {
                Text(CompanyLookWords.wait(weeks: wait) + " Or skip the wait for \(StoreText.gold(CompanyRenameHost.skipPrice)).")
                    .mbText(.body, color: MB.caution).fixedSize(horizontal: false, vertical: true)
            }
            CompanySign(name: clean.isEmpty ? co.name : clean, logoID: look.logo, tradeID: co.type, hue: look.banner, mark: "", style: look.sign, lettering: look.lettering)
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                MBField(text: $name, placeholder: "New name")
                    .accessibilityIdentifier("company-name-field")
                Text("now " + co.name).mbText(.caption, color: MB.inkSoft)
                if NameFilter.isBlocked(clean) { Text("That name is not allowed.").mbText(.caption, color: MB.loss) }
            }
            layout {
                figure(cost, "the price")
                figure(CompanyLookWords.lost(keeps: e.data.balance.oneName.rebrandKeeps), "customers lose track of you")
                figure("\(GameEngine.renameCooldownWeeks) weeks", "until you can change it again")
            }
            Button(CompanyLookWords.renameButton(cost: cost, skip: wait > 0)) { MBHaptics.play(.tick); pay(clean) }
                .buttonStyle(MBPrimaryButtonStyle(size: .large))
                .frame(maxWidth: .infinity)
                .disabled(clean.count < 2 || clean == co.name || NameFilter.isBlocked(clean))
                .accessibilityIdentifier("company-name-save")
            Button("Keep the old name") { MBHaptics.play(.tick); dismiss() }
                .buttonStyle(MBQuietButtonStyle(textOnly: true))
                .frame(maxWidth: .infinity)
                .accessibilityIdentifier("company-name-keep")
        }
    }

    private func figure(_ value: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(value).mbText(.name, color: MB.ink).lineLimit(1).minimumScaleFactor(0.6)
            Text(label).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private func pay(_ newName: String) {
        let id: Int = companyID
        guard skip else {
            if CompanyRenameHost.rename(store, id, to: newName, skip: false) { dismiss() }
            return
        }
        StorePurchase.ask(.service("Skip the name wait", CompanyRenameHost.skipPrice), pending: $pending, priceShown: true,
                          onShort: { (price: Int) in shortNeed = price; shortOfGold = true }, then: { (done: Bool) in
            if done, CompanyRenameHost.rename(store, id, to: newName, skip: true) { dismiss() }
        })
    }
}

struct CompanyLookPreview: View {
    var company: Company
    var look: BusinessLook

    static func face(_ engine: GameEngine, _ company: Company, _ look: BusinessLook) -> CompanyFace {
        let review: ReviewSummary = engine.reviewSummary(company, limit: 1)
        return CompanyFace(name: company.name, detail: engine.tradeName(company) + " \u{00B7} " + engine.cityName(company), tradeID: company.type,
                           logoID: look.logo, hue: look.banner, mark: "", backdropID: look.banner,
                           rating: review.enough ? NumberStyle.home.number(review.rating, decimals: 1) + " of 5" : "",
                           funder: FunderShared.shared.mine?.tier?.rawValue ?? "")
    }

    var body: some View {
        HStack(alignment: .top, spacing: MB.Space.s) {
            page
            block
        }
    }

    private var page: some View {
        let colours: CompanyLook = CompanyLook.of(hue: look.banner, tradeID: company.type)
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
            LogoTile(logoID: look.logo, tradeID: company.type, hue: look.banner, mark: "", size: 36)
                .padding(.leading, MB.Space.m)
                .padding(.top, MB.Space.xxl)
        }
        .clipShape(RoundedRectangle(cornerRadius: MB.Radius.stage, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Preview of the company page")
    }

    private var block: some View {
        let colours: CompanyLook = CompanyLook.of(hue: look.banner, tradeID: company.type)
        return VStack(alignment: .leading, spacing: 0) {
            LogoTile(logoID: look.logo, tradeID: company.type, hue: look.banner, mark: "", size: 40)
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
            CompanyLookPicture(backdropID: look.banner, tradeID: company.type, hue: look.banner, height: Self.height)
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
                                  leading: { LogoTile(logoID: look.logo, tradeID: co.type, hue: look.banner, mark: "", size: MBRowMetrics.slot) },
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
