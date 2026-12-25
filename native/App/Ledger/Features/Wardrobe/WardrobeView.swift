import SwiftUI
import GameCore
import Simulation

enum WardrobePart: String, CaseIterable, Hashable {
    case you = "You", appLook = "App", businesses = "Businesses"
}

@MainActor
final class WardrobeFocus {
    static let shared = WardrobeFocus()
    var part: WardrobePart?
    var youTab: WardrobeTab?
    var lookTab: AppLookTab?
    var pickedID: String?

    func show(_ reward: SeasonReward?) {
        clear()
        guard let reward else { return }
        switch reward.kind {
        case .bankCard: part = .appLook; lookTab = .card
        case .screenBackground: part = .appLook; lookTab = .background
        case .backdrop where !reward.fitsPlayerCard: part = .businesses
        case .backdrop, .profileCard: part = .you; youTab = .backdrop
        case .richListFlair: part = .you; youTab = .flair
        case .outfit: part = .you; youTab = .outfit
        case .hair: part = .you; youTab = .hair
        case .face, .skin: part = .you; youTab = .face
        case .companyCard, .buildingStyle: part = .businesses
        default: return
        }
        pickedID = reward.id
    }

    func clear() {
        part = nil
        youTab = nil
        lookTab = nil
        pickedID = nil
    }
}

enum MyLookRoute: Hashable {
    case more
    case name
    case stage(LookSide)
    case company(Int)
    case things
    case clothes
}

struct MyLookAsk {
    var tab: WardrobeTab
    var route: MyLookRoute?

    static func make(part: WardrobePart?, youTab: WardrobeTab?, lookTab: AppLookTab?, companyID: Int?) -> MyLookAsk {
        let look: [WardrobeTab] = [.outfit, .hair, .face]
        var ask = MyLookAsk(tab: youTab.flatMap { (t: WardrobeTab) -> WardrobeTab? in look.contains(t) ? t : nil } ?? .outfit, route: nil)
        switch part {
        case .appLook: ask.route = .stage(lookTab == .card ? .card : .home)
        case .businesses: ask.route = companyID.map { (id: Int) -> MyLookRoute in .company(id) }
        case .you:
            if youTab == .backdrop { ask.route = .stage(.profile) }
            if youTab == .flair || youTab == .name { ask.route = .name }
        case nil: break
        }
        return ask
    }
}

struct WardrobeView: View {
    @Environment(GameStore.self) var store
    @Environment(OnlineSession.self) private var online
    @ObservedObject private var season = SeasonModel.shared
    @ObservedObject private var avatars = AvatarModel.shared
    @ObservedObject private var local = ProfileLocal.shared
    private let session = StoreSession.shared
    @State private var tab: WardrobeTab = .outfit
    @State private var summary: WardrobeSummary?
    @State private var pickedID: String?
    @State private var wanted: String?
    @State private var trial: AvatarLook?
    @State private var route: MyLookRoute?
    @State private var tryOn: TryOnRequest?
    @State private var shortOfGold = false
    @State private var shortNeed = 0
    @State private var room: CGFloat = 320

    private static let tabs: [WardrobeTab] = [.outfit, .hair, .face]

    static func tabTitle(_ tab: WardrobeTab) -> String { tab == .outfit ? "Clothes" : tab.rawValue }

    private var shownLook: AvatarLook { trial ?? local.avatar }
    private var items: [WardrobeItem] { summary?.items(tab) ?? [] }
    private var swatches: [WardrobeItem] { summary?.swatches(tab) ?? [] }
    private var picked: WardrobeItem? { (items + swatches).first { (i: WardrobeItem) -> Bool in i.id == pickedID } }

    private var buildKey: String { "\(season.pass.owned.count)|\(local.avatar.code)|\(shownLook.skin)|\(session.state.cabinet.items.count)" }

    var body: some View {
        MBScroll(lazy: false) {
            VStack(spacing: MB.Space.m) {
                HalfBodyAvatar(look: shownLook, width: min(room * 0.82, 340))
                    .accessibilityIdentifier("wardrobe-you-stage")
                nameRow
                MBSegmented(selection: $tab, items: Self.tabs, title: { (t: WardrobeTab) -> String in Self.tabTitle(t) }, style: .tabs, label: "Your look",
                            identifier: { (t: WardrobeTab) -> String in "wardrobe-tab-" + t.rawValue })
                    .editorTabSize()
                if !swatches.isEmpty { swatchRow }
                LookChoiceRow(items: items, pickedID: pickedID, tileWidth: 92, onPick: { (i: WardrobeItem) in pick(i) })
                    .id(tab)
                Button { MBHaptics.play(.tick); route = .more } label: {
                    MBRow(title: "Name, card and more", subtitle: "Emblem, backgrounds, company logos", chevron: true,
                          leading: { MBIconView(.edit, size: MB.Icon.l, color: MB.brass) })
                }
                .buttonStyle(MBRowButtonStyle())
                .accessibilityIdentifier("wardrobe-more")
            }
            .frame(maxWidth: .infinity)
            .onGeometryChange(for: CGFloat.self) { (g: GeometryProxy) -> CGFloat in g.size.width } action: { (w: CGFloat) in room = w }
        }
        .mbScreen(title: "My look", accent: PhoneApp.profile.mbAccent, trailing: { MBGoldPill(id: "wardrobe") })
        .cosmeticTryOn($tryOn, onShort: { (price: Int) in shortNeed = price; shortOfGold = true })
        .mbSheet(isPresented: $shortOfGold, title: "Not enough gold", detent: .page) {
            ShortOfGoldCard(needed: shortNeed, onPacks: { shortOfGold = false; StorePurchase.afterPopup { store.openStoreGold() } })
        }
        .navigationDestination(item: $route) { (r: MyLookRoute) in destination(r) }
        .task {
            await session.load()
            if let e = store.engine { avatars.note(rank: e.playerRank.index, badges: e.goalOutfits, level: e.playerLevel.level) }
        }
        .task(id: buildKey) {
            summary = WardrobeSummary.make(local: local, season: season, avatars: avatars, cabinet: session.state.cabinet, look: shownLook)
            if let id = wanted, let item = (items + swatches).first(where: { (i: WardrobeItem) -> Bool in i.id == id }) {
                wanted = nil
                pick(item)
            } else if picked == nil {
                place()
            }
        }
        .onChange(of: tab) { _, _ in place() }
        .onAppear { answer() }
        .onChange(of: LookSync.signature) { _, _ in LookSync.push(online) }
    }

    private func answer() {
        let focus = WardrobeFocus.shared
        guard focus.part != nil else { return }
        let ask = MyLookAsk.make(part: focus.part, youTab: focus.youTab, lookTab: focus.lookTab,
                                 companyID: store.engine?.state.companies.first { (c: Company) -> Bool in c.status.isLive }?.id)
        tab = ask.tab
        wanted = focus.pickedID
        route = ask.route
        focus.clear()
    }

    private var nameRow: some View {
        HStack(spacing: MB.Space.s) {
            VStack(alignment: .leading, spacing: 0) {
                Text(picked?.title ?? "").mbText(.pageTitle, color: MB.ink).lineLimit(2).minimumScaleFactor(0.7).accessibilityAddTraits(.isHeader)
                Text(picked.map { (i: WardrobeItem) -> String in Self.line(i) } ?? "").mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if let item = picked, !item.worn {
                if item.owned {
                    Button("Wear it") { wear() }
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

    static func line(_ item: WardrobeItem) -> String {
        if item.worn { return "You are wearing it." }
        if item.owned { return "It is yours." }
        if let price = item.price { return "Costs " + StoreText.gold(price) + "." }
        return item.how
    }

    private var swatchRow: some View {
        ScrollView(.horizontal) {
            HStack(spacing: MB.Space.s) {
                ForEach(swatches) { (s: WardrobeItem) in
                    let on: Bool = pickedID == s.id
                    Button { MBHaptics.play(.select); pick(s) } label: {
                        ZStack {
                            Circle().fill(MBInk(MB.well))
                            if case .swatch(let hex) = s.art { Circle().fill(MB.swatch(UInt32(truncatingIfNeeded: hex))).frame(width: 24, height: 24).opacity(s.owned ? 1 : 0.5) }
                        }
                        .frame(width: 36, height: 36)
                        .overlay(Circle().strokeBorder(MBInk(on ? MB.selectedEdge : Color.clear), lineWidth: 1.5))
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(MBPressStyle())
                    .accessibilityLabel(s.title + (s.owned ? "" : ", locked"))
                    .accessibilityAddTraits(on ? .isSelected : [])
                    .accessibilityIdentifier("wardrobe-swatch-" + s.id)
                }
            }
        }
        .scrollIndicators(.hidden)
    }

    private func place() {
        trial = nil
        pickedID = items.first { (i: WardrobeItem) -> Bool in i.worn }?.id ?? items.first?.id
    }

    private func pick(_ item: WardrobeItem) {
        pickedID = item.id
        let next: AvatarLook = shownLook.applying(item)
        trial = next == local.avatar ? nil : next
    }

    private func wear() {
        guard let item = picked, item.owned else { return }
        MBHaptics.play(.stamp)
        local.setAvatar(shownLook.applying(item))
        trial = nil
    }

    @ViewBuilder private func destination(_ r: MyLookRoute) -> some View {
        switch r {
        case .more: MyCardPage()
        case .name: MyNamePage()
        case .stage(let side): LookStagePage(side: side)
        case .company(let id): CompanyLookPage(companyID: id)
        case .things: MyThingsPage()
        case .clothes: MyClothesPage()
        }
    }
}
