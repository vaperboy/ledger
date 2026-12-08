import SwiftUI
import GameCore
import Businesses
import Countries
import Simulation

struct CompanyCustomiseButton: View {
    var companyID: Int
    @Environment(GameStore.self) private var store

    var body: some View {
        MBRoundButton(icon: .edit, label: "Customise") { MBHaptics.play(.tick); store.push(.companyCustomise(companyID)) }
            .accessibilityHint("Name, logo and banner")
            .accessibilityIdentifier("company-customise")
    }
}

struct CustomiseSummary {
    var owned: [SeasonReward]

    static func make(ownedIDs: Set<String>) -> CustomiseSummary {
        var seen = Set<String>()
        let all: [SeasonReward] = (SeasonRewards.all + GoldCosmetics.all.map { (g: GoldCosmetic) -> SeasonReward in g.item })
            .filter { (r: SeasonReward) -> Bool in LookKit.fitsCompanyGround(r) && ownedIDs.contains(r.id) && seen.insert(r.id).inserted }
        let owned: [SeasonReward] = all.sorted { (a: SeasonReward, b: SeasonReward) -> Bool in
            a.kind == b.kind ? a.title < b.title : a.kind == .backdrop
        }
        return CustomiseSummary(owned: owned)
    }
}

struct CompanyCardShare: Transferable, @unchecked Sendable {
    var name: String
    var logoID: String
    var backdrop: SeasonReward?
    var tradeID: String

    @MainActor func render() -> Data {
        let page = CompanyCardView(name: name, def: nil, logoID: logoID, backdrop: backdrop, tradeID: tradeID, still: true)
            .frame(width: 360)
            .padding(MB.Space.l)
            .background(MB.ground)
            .environment(\.colorScheme, .dark)
        let renderer = ImageRenderer(content: page)
        renderer.scale = 3
        return renderer.uiImage?.pngData() ?? Data()
    }

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .png) { (item: CompanyCardShare) -> Data in
            await item.render()
        }
    }
}

struct CompanyCustomiseView: View {
    enum Part: String, CaseIterable, Identifiable {
        case name, logo, banner
        var id: String { rawValue }
        var title: String { rawValue.capitalized }
    }

    static let barClearance: CGFloat = 130

    var companyID: Int
    @Environment(GameStore.self) var store
    @Environment(\.dismiss) private var dismiss
    @Environment(Entitlements.self) private var ent
    @ObservedObject private var season = SeasonModel.shared
    private let session = StoreSession.shared
    @State private var part: Part = .banner
    @State private var renaming = false
    @State private var pending: PendingAction?
    @State private var note = ""
    @State private var shakes: [String: Int] = [:]

    private let columns: [GridItem] = [GridItem(.adaptive(minimum: 92), spacing: MB.Space.s, alignment: .top)]

    private var planPerks: Set<String> { PlanPerks.perks(owned: ent.effective.owned) }

    var body: some View {
        Group {
            if let e = store.engine, let co = e.state.company(companyID) {
                ScrollView {
                    VStack(alignment: .leading, spacing: MB.Space.l) {
                        preview(e, co)
                        MBSegmented(selection: $part, items: Part.allCases, title: { (p: Part) -> String in p.title }, style: .tabs, label: "Customise",
                                    identifier: { (p: Part) -> String in "company-look-" + p.rawValue })
                        if !note.isEmpty { Text(note).mbText(.caption, color: MB.brass).frame(maxWidth: .infinity, alignment: .leading).lineLimit(3) }
                        content(e, co)
                    }
                    .padding(.horizontal, MB.Space.page).padding(.top, MB.Space.s).padding(.bottom, Self.barClearance)
                    .frame(maxWidth: 760).frame(maxWidth: .infinity)
                }
                .scrollIndicators(.hidden)
            } else {
                MBEmptyState(drawing: .emptyCompanyGone, title: "This company no longer exists.", actionTitle: "Back", action: { dismiss() })
                    .frame(maxWidth: .infinity, minHeight: 360)
                    .padding(.top, MB.Space.xxl)
                    .accessibilityIdentifier("empty-companyGone")
            }
        }
        .mbScreen(title: "Customise", subtitle: store.engine?.state.company(companyID)?.name ?? "")
        .mbConfirm($pending)
        .companyRename(companyID: companyID, isPresented: $renaming)
        .task { await session.load() }
    }

    private func preview(_ e: GameEngine, _ co: Company) -> some View {
        let backdrop: SeasonReward? = LookKit.companyGround(e, co.id)
        let logoID: String = e.companyLogoID(companyID: co.id)
        return VStack(alignment: .leading, spacing: MB.Space.s) {
            Text("As other players see it").mbText(.caption, color: MB.inkFaint)
            CompanyCardView(name: co.name, def: nil, logoID: logoID, backdrop: backdrop, tradeID: co.type,
                            onLogo: { part = .logo; note = "" },
                            onName: { part = .name; note = ""; renaming = true },
                            onBanner: { part = .banner; note = "" })
                .id((backdrop?.id ?? "") + "|" + logoID)
                .transition(.opacity)
                .animation(MBMotion.enter, value: (backdrop?.id ?? "") + "|" + logoID)
                .mbCard(lift: .flat)
            ShareLink(item: CompanyCardShare(name: co.name, logoID: logoID, backdrop: backdrop, tradeID: co.type),
                      preview: SharePreview("Company card")) {
                Text("Share")
            }
            .buttonStyle(MBSecondaryButtonStyle(size: .small))
            .accessibilityIdentifier("company-card-share")
        }
    }

    @ViewBuilder private func content(_ e: GameEngine, _ co: Company) -> some View {
        switch part {
        case .name: nameSection(e, co)
        case .banner: bannerGrid(e, co)
        case .logo: logoGrid(e, co)
        }
    }

    private func replace(_ item: String, on other: String, then run: @escaping () -> Void) {
        pending = PendingAction(title: "Replace?", message: item + " is on " + other + ". Move it here?", button: "Move", alwaysAsk: true, run: run)
    }

    private func refuse(_ id: String, _ text: String) {
        MBHaptics.play(.refuse)
        MBSound.play(.refuse)
        shakes[id, default: 0] += 1
        note = text
    }

    private func nameSection(_ e: GameEngine, _ co: Company) -> some View {
        let left: Int = e.renameCooldownLeft(companyID: co.id)
        let cur: Currency = e.currency(for: co)
        let cost: Double = e.renameCost(companyID: co.id)
        let inChain: Bool = e.chainOf(companyID: co.id) != nil
        return VStack(alignment: .leading, spacing: MB.Space.s) {
            Text(co.name).mbText(.screenTitle)
            if inChain {
                Text("This store carries its chain's name. Rebranding the whole chain is done from the chain.").mbText(.caption, color: MB.inkSoft)
            } else {
                Text(left > 0 ? "The name can change again in \(left) \(left == 1 ? "week" : "weeks"). Costs \(cur.display(cost))."
                              : "Costs \(cur.display(cost)); about a third of customers lose track of you. Then you wait \(GameEngine.renameCooldownWeeks) weeks.")
                    .mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                Button("Rename") { MBHaptics.play(.tick); renaming = true }
                    .buttonStyle(MBPrimaryButtonStyle(size: .regular))
                    .accessibilityIdentifier("company-rename")
            }
        }
    }

    private func bannerGrid(_ e: GameEngine, _ co: Company) -> some View {
        let current: String = LookKit.companyGround(e, co.id)?.id ?? ""
        let summary: CustomiseSummary = CustomiseSummary.make(ownedIDs: LookKit.ownedLooks(level: e.playerLevel.level))
        let screen: MBSkinItem = MBSkinCatalog.background(season.pass.equipped[SeasonReward.Kind.screenBackground.rawValue])
        let id: Int = co.id
        return VStack(alignment: .leading, spacing: MB.Space.s) {
            Text("Fills the top of this company and the background of its screens.").mbText(.caption, color: MB.inkSoft)
            LazyVGrid(columns: columns, spacing: MB.Space.s) {
                LookTile(title: screen.title, note: "Your background", worn: current.isEmpty, wornText: "On this company", locked: false, id: "company-banner-default",
                         art: Group { if let r = SeasonRewards.item(screen.id) { ItemArt(reward: r, rarity: GoldCosmetics.cosmetic(r.id)?.rarity, size: 48, wide: true) } }) {
                    MBHaptics.play(.select)
                    note = ""
                    withAnimation(MBMotion.enter) {
                        _ = store.act { (g: inout GameEngine) -> Void in _ = g.setCompanyBackdrop(companyID: id, id: "") }
                    }
                }
                ForEach(summary.owned) { (r: SeasonReward) in
                    LookTile(title: r.title, note: "", worn: current == r.id, wornText: "On this company", locked: false, id: "company-banner-" + r.id,
                             art: ItemArt(reward: r, rarity: GoldCosmetics.cosmetic(r.id)?.rarity, size: 48, wide: true)) {
                        MBHaptics.play(.select)
                        note = ""
                        let next: String = current == r.id ? "" : r.id
                        withAnimation(MBMotion.enter) {
                            _ = store.act { (g: inout GameEngine) -> Void in _ = g.setCompanyBackdrop(companyID: id, id: next) }
                        }
                    }
                }
            }
        }
    }

    private func logoGrid(_ e: GameEngine, _ co: Company) -> some View {
        let current: String = e.companyLogoID(companyID: co.id)
        return LazyVGrid(columns: columns, spacing: MB.Space.s) {
            ForEach(e.logoChoices(perks: planPerks)) { (c: LogoChoice) in
                let elsewhere: String? = e.companyUsingLogo(c.id, besides: co.id)?.name
                LookTile(title: c.logo.name, note: c.unlocked ? (elsewhere.map { (n: String) -> String in "On " + n } ?? "") : c.how, worn: c.id == current, wornText: "In use", locked: !c.unlocked,
                         id: "company-logo-" + c.id, art: LogoBadge(logoID: c.id, size: 48), action: { pickLogo(c, current: current, elsewhere: elsewhere) })
                    .mbShake(shakes[c.id, default: 0])
            }
        }
    }

    private func pickLogo(_ c: LogoChoice, current: String, elsewhere: String?) {
        let id: Int = companyID
        let logoID: String = c.id
        let perks: Set<String> = planPerks
        guard c.unlocked else { refuse(c.id, c.logo.name + ": " + c.how); return }
        let apply: () -> Void = {
            MBHaptics.play(.stamp)
            MBSound.play(.stamp)
            _ = store.act { (e: inout GameEngine) -> Void in _ = e.setCompanyLogo(companyID: id, logoID: logoID, perks: perks) }
            note = ""
        }
        if c.id == current {
            MBHaptics.play(.tick)
            _ = store.act { (e: inout GameEngine) -> Void in e.clearCompanyLogo(companyID: id) }
        } else if let other = elsewhere {
            replace(c.logo.name, on: other, then: apply)
        } else {
            apply()
        }
    }
}
