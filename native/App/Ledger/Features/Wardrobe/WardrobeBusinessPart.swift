import SwiftUI
import GameCore
import Businesses
import Countries
import Simulation

struct BusinessLook: Equatable {
    var hue = ""
    var mark = ""
    var logo = ""
    var banner = ""
}

enum BusinessTab: String, CaseIterable, Hashable {
    case colour = "Colour", icon = "Icon", banner = "Banner", name = "Name"

    var title: String { self == .icon ? "Logo" : rawValue }
}

struct WardrobeBusinessPart: View {
    var initialCompanyID: Int?
    @Binding var pending: PendingAction?

    @Environment(GameStore.self) var store
    @Environment(Entitlements.self) private var ent
    @ObservedObject private var season = SeasonModel.shared
    @State private var companyID: Int?
    @State private var tab: BusinessTab = .colour
    @State private var trial: BusinessLook?
    @State private var pickedID: String?
    @State private var renaming = false
    @State private var note = ""
    @AppStorage("ledger.businessLookExplained") private var explained = false

    private var activeID: Int {
        companyID ?? initialCompanyID ?? store.engine?.state.companies.first(where: { (c: Company) -> Bool in c.status.isLive })?.id ?? -1
    }

    private var planPerks: Set<String> { PlanPerks.perks(owned: ent.effective.owned) }

    var body: some View {
        Group {
            if let e = store.engine, let co = e.state.company(activeID) {
                content(e, co)
            } else {
                MBScroll { MBEmptyState.nothingYet(title: "Start a business and its look is chosen here.") }
            }
        }
        .companyRename(companyID: activeID, isPresented: $renaming)
        .onChange(of: companyID) { _, _ in trial = nil; pickedID = nil; note = "" }
        .onChange(of: tab) { _, _ in pickedID = nil }
    }

    private func current(_ e: GameEngine, _ co: Company) -> BusinessLook {
        let style: (theme: String, badge: String) = e.companyStyle(companyID: co.id)
        return BusinessLook(hue: style.theme, mark: style.badge, logo: e.companyLogoID(companyID: co.id), banner: LookKit.companyGround(e, co.id)?.id ?? "")
    }

    @ViewBuilder private func content(_ e: GameEngine, _ co: Company) -> some View {
        let now: BusinessLook = current(e, co)
        let shown: BusinessLook = trial ?? now
        let picked: WardrobeItem = chosen(e, co, shown) ?? (shown == now ? placeholder : newLook)
        LookEditor(item: tab == .name ? nil : picked, changed: shown != now, onUse: { commit(e, co, now, shown) }) {
            VStack(spacing: MB.Space.m) {
                chips(e, co)
                CompanyLookPreview(engine: e, company: co, look: shown)
                share(CompanyLookPreview.face(e, co, shown))
                if !note.isEmpty { Text(note).mbText(.caption, color: MB.brass).fixedSize(horizontal: false, vertical: true) }
            }
        } tabs: {
            VStack(spacing: MB.Space.m) {
                if !explained { BusinessLookIntro { MBHaptics.play(.tick); withAnimation(MBMotion.enter) { explained = true } } }
                MBSegmented(selection: $tab, items: BusinessTab.allCases, title: { (t: BusinessTab) -> String in t.title }, style: .tabs, label: "Business look",
                            identifier: { (t: BusinessTab) -> String in "company-look-" + t.rawValue.lowercased() })
            }
        } choices: {
            switch tab {
            case .name: nameSection(e, co)
            case .colour: row(colourItems(shown), now, shown)
            case .icon: row(iconItems(e, co, shown) + WardrobeOrder.sorted(logoItems(e, shown)), now, shown)
            case .banner: row(bannerItems(e, shown), now, shown)
            }
        }
    }

    private func row(_ items: [WardrobeItem], _ now: BusinessLook, _ shown: BusinessLook) -> some View {
        LookChoiceRow(items: items, pickedID: pickedID, onPick: { (i: WardrobeItem) in pick(i, now, shown) })
            .id(tab)
    }

    private func chosen(_ e: GameEngine, _ co: Company, _ shown: BusinessLook) -> WardrobeItem? {
        let all: [WardrobeItem] = colourItems(shown) + iconItems(e, co, shown) + logoItems(e, shown) + bannerItems(e, shown)
        return all.first { (i: WardrobeItem) -> Bool in i.id == pickedID }
    }

    private func share(_ face: CompanyFace) -> some View {
        ShareLink(item: CompanyCardShare(face: face), preview: SharePreview("Company card")) {
            Text("Share")
        }
        .buttonStyle(MBQuietButtonStyle(textOnly: true))
        .accessibilityIdentifier("company-card-share")
    }

    @ViewBuilder private func chips(_ e: GameEngine, _ co: Company) -> some View {
        let live: [Company] = e.state.companies.filter { (c: Company) -> Bool in c.status.isLive }
        if live.count > 1 {
            ScrollView(.horizontal) {
                HStack(spacing: MB.Space.s) {
                    ForEach(live) { (c: Company) in
                        Button { MBHaptics.play(.select); companyID = c.id } label: {
                            Text(c.name).mbText(.caption, color: c.id == co.id ? MB.brassInk : MB.ink).lineLimit(1)
                                .padding(.horizontal, MB.Space.m)
                                .frame(minHeight: MB.Space.touch)
                                .background(Capsule().fill(MBInk(c.id == co.id ? MB.brass : MB.well)))
                        }
                        .buttonStyle(MBPressStyle())
                        .accessibilityIdentifier("wardrobe-business-\(c.id)")
                    }
                }
            }
            .scrollIndicators(.hidden)
        }
    }

    private var newLook: WardrobeItem {
        WardrobeItem(id: "new", title: "Your new look", owned: true, worn: false, how: "", source: .other, rarity: nil, art: .swatch(0))
    }

    private var placeholder: WardrobeItem {
        WardrobeItem(id: "none", title: "Try a look", owned: false, worn: false, how: "Tap one below to see it here.", source: .other, rarity: nil, art: .swatch(0))
    }

    private func nameSection(_ e: GameEngine, _ co: Company) -> some View {
        let left: Int = e.renameCooldownLeft(companyID: co.id)
        let cur: Currency = e.currency(for: co)
        let cost: Double = e.renameCost(companyID: co.id)
        return VStack(alignment: .leading, spacing: MB.Space.s) {
            Text(left > 0 ? "The name can change again in \(left) \(left == 1 ? "week" : "weeks"). Costs \(cur.amount(cost))."
                          : "Costs \(cur.amount(cost)); about a third of customers lose track of you. Then you wait \(GameEngine.renameCooldownWeeks) weeks.")
                .mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            Button("Rename") { MBHaptics.play(.tick); renaming = true }
                .buttonStyle(MBPrimaryButtonStyle(size: .small))
                .accessibilityIdentifier("company-rename")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func colourItems(_ shown: BusinessLook) -> [WardrobeItem] {
        let none = WardrobeItem(id: "hue.", title: "Original", owned: true, worn: shown.hue.isEmpty, how: "", source: .other, rarity: nil, art: .swatch(0x55606B))
        return [none] + BusinessEmblem.colours.map { (c: BusinessColourChoice) -> WardrobeItem in
            WardrobeItem(id: "hue." + c.id, title: c.name, owned: true, worn: shown.hue == c.id && shown.logo.isEmpty, how: "", source: .other, rarity: nil, art: .swatch(Int(c.top)))
        }
    }

    private func iconItems(_ e: GameEngine, _ co: Company, _ shown: BusinessLook) -> [WardrobeItem] {
        let own: EmblemSpec = BusinessEmblem.spec(tradeID: co.type, hue: shown.hue, mark: "") ?? EmblemCatalog.trade(co.type) ?? EmblemCatalog.neutral
        let none = WardrobeItem(id: "mark.", title: "Original", owned: true, worn: shown.mark.isEmpty && shown.logo.isEmpty, how: "", source: .other, rarity: nil, art: .emblem(own))
        return [none] + BusinessEmblem.icons.map { (i: BusinessIconChoice) -> WardrobeItem in
            let spec: EmblemSpec = BusinessEmblem.spec(tradeID: co.type, hue: shown.hue, mark: i.id) ?? own
            return WardrobeItem(id: "mark." + i.id, title: e.data.catalog[i.id]?.name ?? i.id, owned: true, worn: shown.mark == i.id && shown.logo.isEmpty, how: "",
                                source: .other, rarity: nil, art: .emblem(spec))
        }
    }

    private func logoItems(_ e: GameEngine, _ shown: BusinessLook) -> [WardrobeItem] {
        e.logoChoices(perks: planPerks).map { (c: LogoChoice) -> WardrobeItem in
            WardrobeItem(id: "logo." + c.id, title: c.logo.name, owned: c.unlocked, worn: shown.logo == c.id, how: c.how, source: .other, rarity: nil, art: .logo(c.id))
        }
    }

    private func bannerItems(_ e: GameEngine, _ shown: BusinessLook) -> [WardrobeItem] {
        let owned: [SeasonReward] = BannerChoices.owned(ownedIDs: LookKit.ownedLooks(level: e.playerLevel.level))
        let screen: MBSkinItem = MBSkinCatalog.background(season.pass.equipped[SeasonReward.Kind.screenBackground.rawValue])
        let none = WardrobeItem(id: "banner.", title: "None", owned: true, worn: shown.banner.isEmpty, how: "", source: .other, rarity: nil, art: .skin(screen))
        return [none] + owned.map { (r: SeasonReward) -> WardrobeItem in
            WardrobeItem(id: "banner." + r.id, title: r.title, owned: true, worn: shown.banner == r.id, how: "", source: .other,
                         rarity: GoldCosmetics.cosmetic(r.id).map { (c: GoldCosmetic) -> MBRarity in MBRarity(c.rarity) }, art: .backdrop(r))
        }
    }

    private func pick(_ item: WardrobeItem, _ now: BusinessLook, _ shown: BusinessLook) {
        pickedID = item.id
        note = ""
        var next: BusinessLook = shown
        let value: String = String(item.id.drop { (c: Character) -> Bool in c != "." }.dropFirst())
        if item.id.hasPrefix("hue.") { next.hue = value; next.logo = "" }
        else if item.id.hasPrefix("mark.") { next.mark = value; next.logo = "" }
        else if item.id.hasPrefix("logo.") {
            guard item.owned else { MBHaptics.play(.refuse); note = item.title + ": " + item.how; return }
            next.logo = value; next.hue = ""; next.mark = ""
        }
        else if item.id.hasPrefix("banner.") { next.banner = value }
        withAnimation(MBMotion.enter) { trial = next == now ? nil : next }
    }

    private func commit(_ e: GameEngine, _ co: Company, _ now: BusinessLook, _ look: BusinessLook) {
        let id: Int = co.id
        let perks: Set<String> = planPerks
        let apply: () -> Void = {
            MBHaptics.play(.stamp)
            MBSound.play(.stamp)
            _ = store.act { (g: inout GameEngine) -> Void in
                if look.logo != now.logo {
                    if look.logo.isEmpty { g.clearCompanyLogo(companyID: id) } else { _ = g.setCompanyLogo(companyID: id, logoID: look.logo, perks: perks) }
                }
                if look.hue != now.hue || look.mark != now.mark { _ = g.setCompanyStyle(companyID: id, theme: look.hue, badge: look.mark) }
                if look.banner != now.banner { _ = g.setCompanyBackdrop(companyID: id, id: look.banner) }
            }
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

struct CompanyLookPreview: View {
    var engine: GameEngine
    var company: Company
    var look: BusinessLook

    static func face(_ engine: GameEngine, _ company: Company, _ look: BusinessLook) -> CompanyFace {
        let review: ReviewSummary = engine.reviewSummary(company, limit: 1)
        return CompanyFace(name: company.name, detail: engine.tradeName(company) + " \u{00B7} " + engine.cityName(company), tradeID: company.type,
                           logoID: look.logo, hue: look.hue, mark: look.mark, backdropID: look.banner,
                           rating: review.enough ? NumberStyle.home.number(review.rating, decimals: 1) : "")
    }

    var body: some View {
        VStack(spacing: MB.Space.s) {
            CompanyCardFace(face: Self.face(engine, company, look), width: 300)
                .accessibilityIdentifier("wardrobe-business-preview")
            HStack(alignment: .top, spacing: MB.Space.s) {
                page
                block
            }
            .frame(width: 300)
        }
    }

    private var page: some View {
        let colours: CompanyLook = CompanyLook.of(hue: look.hue, tradeID: company.type)
        let banner: SeasonReward? = LookKit.item(look.banner)
        return VStack(spacing: MB.Space.snug) {
            LogoTile(logoID: look.logo, tradeID: company.type, hue: look.hue, mark: look.mark, size: 34)
            Text(company.name).mbText(.caption, color: .white).lineLimit(1).mbPictureText()
            Capsule().fill(colours.accent).frame(width: 70, height: 16)
        }
        .padding(MB.Space.s)
        .frame(maxWidth: .infinity, minHeight: 104)
        .background {
            ZStack {
                LinearGradient(colors: [colours.top, colours.bottom], startPoint: .top, endPoint: .bottom)
                if let banner { BackdropFill(reward: banner, scrim: 0.3) }
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous))
        .overlay(alignment: .bottom) { caption("Company page") }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Preview of the company page")
    }

    private var block: some View {
        let colours: CompanyLook = CompanyLook.of(hue: look.hue, tradeID: company.type)
        return VStack(alignment: .leading, spacing: MB.Space.xs) {
            LogoTile(logoID: look.logo, tradeID: company.type, hue: look.hue, mark: look.mark, size: 34)
            Text(company.name).mbText(.caption, color: colours.ink).lineLimit(1)
            Spacer(minLength: 16)
        }
        .padding(MB.Space.s)
        .frame(maxWidth: .infinity, minHeight: 104, alignment: .topLeading)
        .background {
            colours.bottom
                .overlay { CompanyBackdrop(backdropID: look.banner, tradeID: company.type) }
                .overlay { colours.bottom.opacity(0.86) }
                .clipped()
        }
        .clipShape(RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous))
        .overlay(alignment: .bottom) { caption("Block in Group") }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Preview of the block in Group")
    }

    private func caption(_ text: String) -> some View {
        Text(text)
            .mbText(.micro, color: .white)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .padding(.horizontal, MB.Space.snug)
            .background(Capsule().fill(LookTone.scrimColour.color.opacity(0.7)))
            .padding(.bottom, MB.Space.xs)
    }
}

struct BusinessLookIntro: View {
    var onDone: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text("This is how other players see you").mbText(.cardTitle, color: MB.ink)
            Text("Your name, colour, icon and banner show wherever players come across this business. Changing the look is free and does not affect sales. Only a new name costs money and customers.")
                .mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            Button("Got it", action: onDone)
                .buttonStyle(MBSecondaryButtonStyle(size: .small))
                .accessibilityIdentifier("business-look-intro-done")
        }
        .padding(MB.Space.l)
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbGlassPanel()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("business-look-intro")
    }
}

enum BannerChoices {
    static func owned(ownedIDs: Set<String>) -> [SeasonReward] {
        var seen = Set<String>()
        let all: [SeasonReward] = (SeasonRewards.all + GoldCosmetics.all.map { (g: GoldCosmetic) -> SeasonReward in g.item })
            .filter { (r: SeasonReward) -> Bool in LookKit.fitsCompanyGround(r) && ownedIDs.contains(r.id) && seen.insert(r.id).inserted }
        return all.sorted { (a: SeasonReward, b: SeasonReward) -> Bool in a.kind == b.kind ? a.title < b.title : a.kind == .backdrop }
    }
}

struct CompanyCardShare: Transferable {
    var face: CompanyFace

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .png) { (item: CompanyCardShare) -> Data in
            await CompanyCardFace.png(item.face)
        }
    }
}
