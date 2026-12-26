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

extension GameStore {
    func openLook(for reward: SeasonReward?) {
        let focus = WardrobeFocus.shared
        focus.show(reward)
        guard focus.part == .businesses else { push(.customise); return }
        focus.clear()
        openCompanyLook()
    }

    func openCompanyLook() {
        let company: Company? = engine?.state.companies.first { (c: Company) -> Bool in c.status.isLive }
        push(company.map { (c: Company) -> NavRoute in .wardrobeBusiness(c.id) } ?? .customise)
    }
}

@MainActor
struct LookTrial: Equatable {
    var kept: AvatarLook?
    var locked: WardrobeItem?

    func look(over worn: AvatarLook) -> AvatarLook {
        let base: AvatarLook = kept ?? worn
        return locked.map { (i: WardrobeItem) -> AvatarLook in base.applying(i) } ?? base
    }

    mutating func pick(_ item: WardrobeItem, over worn: AvatarLook) {
        if item.owned {
            let next: AvatarLook = (kept ?? worn).applying(item)
            kept = next == worn ? nil : next
            locked = nil
        } else {
            locked = item
        }
    }

    func wearing(_ item: WardrobeItem, over worn: AvatarLook) -> AvatarLook? {
        item.owned ? (kept ?? worn).applying(item) : nil
    }
}

enum MyLookRoute: Hashable {
    case more
    case name(String?)
    case stage(LookSide, String?)
    case things
    case clothes
}

struct MyLookAsk {
    var tab: WardrobeTab
    var route: MyLookRoute?

    static func make(part: WardrobePart?, youTab: WardrobeTab?, lookTab: AppLookTab?, pickedID: String? = nil) -> MyLookAsk {
        let look: [WardrobeTab] = [.outfit, .hair, .face]
        var ask = MyLookAsk(tab: youTab.flatMap { (t: WardrobeTab) -> WardrobeTab? in look.contains(t) ? t : nil } ?? .outfit, route: nil)
        switch part {
        case .appLook: ask.route = lookTab.map { (t: AppLookTab) -> MyLookRoute in .stage(t == .card ? .card : .home, pickedID) }
        case .you:
            if youTab == .backdrop { ask.route = .stage(.profile, pickedID) }
            if youTab == .flair || youTab == .name { ask.route = .name(pickedID) }
        case .businesses, nil: break
        }
        return ask
    }
}

struct LookFigure: View {
    var look: AvatarLook
    var width: CGFloat

    static let emptyTop: CGFloat = 0.09

    static func height(_ width: CGFloat) -> CGFloat { width * AvatarArt.aspect * (1 - emptyTop) }

    var body: some View {
        HalfBodyAvatar(look: look, width: width)
            .frame(height: Self.height(width), alignment: .bottom)
            .clipped()
            .mask(LinearGradient(stops: [.init(color: .black, location: 0.8), .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom))
    }
}

struct LookStage: View {
    var look: AvatarLook

    static let widest: CGFloat = 420
    static let spill: CGFloat = 1.04

    static func figureWidth(column: CGFloat) -> CGFloat { min(column * spill, widest) }

    var body: some View {
        Color.clear
            .aspectRatio(1 / (Self.spill * LookFigure.height(1)), contentMode: .fit)
            .frame(maxWidth: Self.widest / Self.spill)
            .overlay {
                GeometryReader { (g: GeometryProxy) in
                    LookFigure(look: look, width: Self.figureWidth(column: g.size.width))
                        .frame(width: g.size.width, height: g.size.height)
                }
            }
    }
}

struct LookStageGround: View {
    var backgroundID: String

    static let share: CGFloat = 0.62

    var body: some View {
        GeometryReader { (g: GeometryProxy) in
            if let reward = SeasonRewards.item(backgroundID) {
                BackdropPicture(reward: reward, tall: true, moving: false)
                    .frame(width: g.size.width, height: g.size.height * Self.share)
                    .overlay(LinearGradient(stops: [.init(color: .black.opacity(0.5), location: 0), .init(color: .black.opacity(0.15), location: 0.35)],
                                            startPoint: .top, endPoint: .bottom))
                    .clipped()
                    .mask(LinearGradient(stops: [.init(color: .black, location: 0.6), .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom))
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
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
    @State private var trial = LookTrial()
    @State private var route: MyLookRoute?
    @State private var selling: String?

    private static let tabs: [WardrobeTab] = [.outfit, .hair, .face, .extras]

    static func tabTitle(_ tab: WardrobeTab) -> String { tab == .outfit ? "Clothes" : tab.rawValue }

    private var shownLook: AvatarLook { trial.look(over: local.avatar) }
    private var items: [WardrobeItem] { summary?.items(tab) ?? [] }
    private var swatches: [WardrobeItem] { summary?.swatches(tab) ?? [] }
    private var picked: WardrobeItem? { (items + swatches).first { (i: WardrobeItem) -> Bool in i.id == pickedID } }

    private var buildKey: String { "\(season.pass.owned.count)|\(avatars.headWear.count)|\(local.avatar.wear)|\(local.avatar.code)|\(shownLook.skin)|\(session.state.cabinet.items.count)" }

    var body: some View {
        MBScroll(lazy: false) {
            VStack(spacing: MB.Space.m) {
                LookStage(look: shownLook)
                    .accessibilityIdentifier("wardrobe-you-stage")
                nameRow
                MBSegmented(selection: $tab, items: Self.tabs, title: { (t: WardrobeTab) -> String in Self.tabTitle(t) }, style: .tabs, label: "Your look",
                            identifier: { (t: WardrobeTab) -> String in "wardrobe-tab-" + t.rawValue })
                    .editorTabSize()
                if !swatches.isEmpty { swatchRow }
                LookChoiceRow(items: items, pickedID: pickedID, tileWidth: 92, onPick: { (i: WardrobeItem) in pick(i) })
                    .id(tab)
                Button { MBHaptics.play(.tick); route = .more } label: {
                    MBRow(title: "Name, card and more", subtitle: "Name, emblem, bank card, backdrop", chevron: true,
                          leading: { MBIconView(.edit, size: MB.Icon.l, color: MB.brass) })
                }
                .buttonStyle(MBRowButtonStyle())
                .accessibilityIdentifier("wardrobe-more")
            }
            .frame(maxWidth: .infinity)
        }
        .background { LookStageGround(backgroundID: PlayerLook.equippedBackgroundID()) }
        .mbScreen(title: "My look", accent: PhoneApp.profile.mbAccent, trailing: { MBGoldPill(id: "wardrobe") })
        .storeLookPage($selling)
        .navigationDestination(item: $route) { (r: MyLookRoute) in destination(r) }
        .task {
            await session.load()
            if let e = store.engine {
                avatars.note(rank: e.playerRank.index, badges: e.goalOutfits, level: e.playerLevel.level)
                avatars.noteHeadWear(HeadWear.earned(e.state.companies, week: e.state.week))
            }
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
                                 pickedID: focus.pickedID)
        tab = ask.tab
        wanted = ask.route == nil ? focus.pickedID : nil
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
            if let item = picked, item.worn, local.avatar.wear.contains(item.id) {
                Button("Take off") { takeOff(item.id) }
                    .buttonStyle(MBPrimaryButtonStyle(size: .large))
                    .fixedSize()
                    .accessibilityIdentifier("wardrobe-take-off")
            }
            if let item = picked, !item.worn {
                if item.owned {
                    Button("Wear it") { wear() }
                        .buttonStyle(MBPrimaryButtonStyle(size: .large))
                        .fixedSize()
                        .accessibilityIdentifier("wardrobe-use")
                } else if let price = item.price {
                    Button("Buy for " + StoreText.gold(price)) { MBHaptics.play(.tick); selling = item.id }
                        .buttonStyle(MBPrimaryButtonStyle(size: .large))
                        .fixedSize()
                        .accessibilityIdentifier("wardrobe-buy")
                }
            }
        }
    }

    static func line(_ item: WardrobeItem) -> String {
        if item.owned, !CharacterLibrary.isDrawn(item.id) { return "New drawing coming." }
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
        trial = LookTrial()
        pickedID = items.first { (i: WardrobeItem) -> Bool in i.worn }?.id ?? items.first?.id
    }

    private func pick(_ item: WardrobeItem) {
        pickedID = item.id
        trial.pick(item, over: local.avatar)
    }

    private func takeOff(_ id: String) {
        var look: AvatarLook = local.avatar
        look.wear.removeAll { $0 == id }
        MBHaptics.play(.tick)
        trial = LookTrial()
        local.setAvatar(look)
    }

    private func wear() {
        guard let item = picked, let look = trial.wearing(item, over: local.avatar) else { return }
        MBHaptics.play(.stamp)
        local.setAvatar(look)
        trial = LookTrial()
    }

    @ViewBuilder private func destination(_ r: MyLookRoute) -> some View {
        switch r {
        case .more: MyCardPage()
        case .name(let id): MyNamePage(picked: id)
        case .stage(let side, let id): LookStagePage(side: side, picked: id)
        case .things: MyThingsPage()
        case .clothes: MyClothesPage()
        }
    }
}
