import SwiftUI
import GameCore
import Simulation

struct CustomiseView: View {
    @Environment(GameStore.self) var store
    @Environment(OnlineSession.self) private var online
    @Environment(\.mbMotion) private var motion
    @Environment(\.dynamicTypeSize) private var typeSize
    @ObservedObject private var season = SeasonModel.shared
    @ObservedObject private var avatars = AvatarModel.shared
    @ObservedObject private var local = ProfileLocal.shared
    private let session = StoreSession.shared
    @State private var tab: WardrobeTab = .outfit
    @State private var summary: WardrobeSummary?
    @State private var centred: String?
    @State private var landed: String?
    @State private var changeKey = 0
    @State private var pending: PendingAction?
    @State private var trial: [String: String] = [:]
    @State private var trialLook: AvatarLook?
    @State private var tryOn: TryOnRequest?

    private let backdropKey: String = SeasonReward.Kind.backdrop.rawValue
    private let flairKey: String = SeasonReward.Kind.richListFlair.rawValue
    private let cardKey: String = SeasonPass.profileCardKey

    private var bigType: Bool { typeSize >= .accessibility1 }
    private var shownLook: AvatarLook { trialLook ?? local.avatar }
    private var trying: Bool { !trial.isEmpty || trialLook != nil }

    private var buildKey: String {
        let equipped: String = season.pass.equipped.sorted { (a: (key: String, value: String), b: (key: String, value: String)) -> Bool in a.key < b.key }
            .map { (e: (key: String, value: String)) -> String in e.key + "=" + e.value }.joined(separator: ",")
        return "\(season.pass.owned.count)|\(equipped)|\(local.avatar.code)|\(session.state.cabinet.items.count)|\(shownLook.skin)"
    }

    private var items: [WardrobeItem] { summary?.items(tab) ?? [] }
    private var current: WardrobeItem? { items.first { (i: WardrobeItem) -> Bool in i.id == centred } }

    var body: some View {
        Group {
            if bigType {
                MBScroll { content }
            } else {
                content
                    .padding(.horizontal, MB.Space.page)
                    .padding(.top, MB.Space.s)
                    .frame(maxWidth: 560)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            }
        }
        .mbScreen(title: "Wardrobe", subtitle: "Swipe to try on", accent: PhoneApp.profile.mbAccent)
        .mbConfirm($pending)
        .cosmeticTryOn($tryOn, onShort: { (_: Int) in StoreFocus.shared.target = "store-gold"; store.openStore() })
        .task {
            await session.load()
            if let e = store.engine { avatars.note(rank: e.playerRank.index, badges: e.goalOutfits, level: e.playerLevel.level) }
        }
        .task(id: buildKey) {
            summary = WardrobeSummary.make(local: local, season: season, avatars: avatars, cabinet: session.state.cabinet, look: shownLook)
            if current == nil { place() }
        }
        .onChange(of: tab) { _, _ in place() }
        .onChange(of: LookSync.signature) { _, _ in LookSync.push(online) }
    }

    private var content: some View {
        VStack(spacing: MB.Space.m) {
            if let kind = tab.skinKind {
                tabs
                if bigType {
                    SkinEquipView(kind: kind)
                } else {
                    ScrollView { SkinEquipView(kind: kind) }.scrollIndicators(.hidden)
                }
            } else {
                WardrobeStage(look: shownLook, backdrop: stageBackdrop, card: stageCard, flair: stageFlair, trying: trying, changeKey: changeKey)
                    .overlay(alignment: .bottomTrailing) {
                        if trying {
                            Button("Stop trying") { MBHaptics.play(.tick); stopTrying() }
                                .buttonStyle(MBQuietButtonStyle(textOnly: true))
                                .padding(MB.Space.m)
                                .accessibilityIdentifier("customise-stop-trying")
                        }
                    }
                tabs
                swatchRow
                if items.isEmpty {
                    MBEmptyState.nothingYet(title: tab == .flair ? "Flairs come from the rich list and the Season Pass." : "Nothing to try on here yet.")
                } else {
                    carousel
                    actionRow
                }
                if !bigType { Spacer(minLength: 0) }
            }
        }
    }

    private var tabs: some View {
        MBSegmented(selection: $tab, items: WardrobeTab.allCases, title: { (t: WardrobeTab) -> String in t.rawValue }, style: .tabs, label: "Wardrobe")
    }

    private var stageBackdrop: SeasonReward? {
        if let t = trial[backdropKey] { return t.isEmpty ? nil : LookKit.item(t) }
        if trial[cardKey] != nil { return nil }
        return season.pass.equipped[backdropKey].flatMap { (id: String) -> SeasonReward? in LookKit.item(id) }
    }

    private var stageCard: CardDef? {
        if let t = trial[cardKey] { return CardCatalog.def(t) }
        if let t = trial[backdropKey], !t.isEmpty { return nil }
        return season.pass.equipped[cardKey].flatMap { (id: String) -> CardDef? in CardCatalog.def(forItem: id) }
    }

    private var stageFlair: SeasonReward? {
        if let t = trial[flairKey] { return t.isEmpty ? nil : LookKit.item(t) }
        return season.pass.equipped[flairKey].flatMap { (id: String) -> SeasonReward? in LookKit.item(id) }
    }

    private var swatchRow: some View {
        let list: [WardrobeItem] = summary?.swatches(tab) ?? []
        return HStack(spacing: MB.Space.s) {
            ForEach(list) { (s: WardrobeItem) in
                let on: Bool = shownLook.applying(s) == shownLook
                Button { MBHaptics.play(.select); try_(look: shownLook.applying(s)) } label: {
                    ZStack {
                        Circle().fill(MB.well)
                        if case .swatch(let hex) = s.art { Circle().fill(MB.swatch(UInt32(truncatingIfNeeded: hex))).frame(width: 24, height: 24).opacity(s.owned ? 1 : 0.5) }
                    }
                    .frame(width: 36, height: 36)
                    .overlay(Circle().strokeBorder(on ? MB.selectedEdge : Color.clear, lineWidth: 1.5))
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(MBPressStyle())
                .accessibilityLabel(s.title + (s.owned ? "" : ", locked"))
                .accessibilityAddTraits(on ? .isSelected : [])
                .accessibilityIdentifier("wardrobe-swatch-" + s.id)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private var carousel: some View {
        GeometryReader { (g: GeometryProxy) in
            ScrollView(.horizontal) {
                LazyHStack(spacing: MB.Space.s) {
                    ForEach(items) { (item: WardrobeItem) in tile(item) }
                }
                .scrollTargetLayout()
            }
            .scrollIndicators(.hidden)
            .scrollTargetBehavior(.viewAligned)
            .scrollPosition(id: $centred, anchor: .center)
            .contentMargins(.horizontal, max(0, (g.size.width - 96) / 2), for: .scrollContent)
            .onScrollPhaseChange { (_: ScrollPhase, phase: ScrollPhase) in
                if phase == .idle { settle() }
            }
        }
        .frame(height: 168)
        .padding(.horizontal, -MB.Space.page)
    }

    private func tile(_ item: WardrobeItem) -> some View {
        let isCentred: Bool = centred == item.id
        let locked: Bool = !item.owned
        let shape = RoundedRectangle(cornerRadius: MB.Radius.well, style: .continuous)
        return Button { MBHaptics.play(.tick); withAnimation(MBMotion.enter) { centred = item.id } } label: {
            VStack(spacing: MB.Space.xs) {
                art(item)
                    .frame(width: 96, height: 120)
                    .saturation(locked ? 0 : 1)
                    .opacity(locked ? 0.45 : 1)
                    .overlay(alignment: .bottomTrailing) {
                        if locked { MBIconView(.lock, size: 14, color: MB.inkSoft).padding(MB.Space.xs) }
                    }
                    .padding(-MB.Space.l)
                    .mbCard(radius: MB.Radius.well, lift: .flat)
                    .mbRarityFrame(item.worn ? nil : item.rarity, radius: MB.Radius.well)
                    .overlay(shape.strokeBorder(item.worn ? MB.brassHi : Color.clear, lineWidth: 1.5))
                    .overlay(alignment: .top) {
                        if item.worn { MBStatusPill(text: "Wearing", state: .ok, overPicture: true).offset(y: -11) }
                    }
                Text(item.title).mbText(.caption, color: locked ? MB.inkFaint : MB.inkSoft).lineLimit(2).frame(width: 96)
            }
            .scaleEffect(motion.reduceMotion ? 1 : (isCentred ? 1.06 : 0.94))
            .animation(MBMotion.enter, value: isCentred)
            .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
        .accessibilityLabel(item.title + (item.worn ? ", wearing" : (locked ? ", locked. " + item.how : "")))
        .accessibilityAddTraits(isCentred ? .isSelected : [])
        .accessibilityIdentifier("wardrobe-item-" + item.id)
    }

    @ViewBuilder private func art(_ item: WardrobeItem) -> some View {
        switch item.art {
        case .outfit(let id):
            if let r = LookKit.item(id) { RewardPicture(item: Unlockable(r), size: 72) } else { Color.clear }
        case .head(let l): AvatarHead(look: l, size: 64)
        case .backdrop(let r): BackdropFill(reward: r, scrim: 0.2).frame(width: 84, height: 84).clipShape(RoundedRectangle(cornerRadius: MB.Radius.thumb, style: .continuous))
        case .card(let d): CardThumb(def: d, width: 72)
        case .flair(let r): FlairMark(reward: r, size: 60)
        case .swatch(let hex): Circle().fill(MB.swatch(UInt32(truncatingIfNeeded: hex))).frame(width: 48, height: 48)
        }
    }

    private var dirtyColour: Bool { tab == .hair && shownLook.hairColour != local.avatar.hairColour }

    @ViewBuilder private var actionRow: some View {
        if let item = current {
            VStack(spacing: MB.Space.s) {
                if let request = TryOnRequest(itemID: item.id) {
                    Button { MBHaptics.play(.tick); tryOn = request } label: {
                        HStack(spacing: MB.Space.xs) {
                            MBIconView(.arrowUpRight, size: MB.Icon.s, color: MB.brass)
                            Text("See it full screen")
                        }
                    }
                    .buttonStyle(MBQuietButtonStyle(textOnly: true))
                    .accessibilityIdentifier("wardrobe-full-preview")
                }
                if item.owned && (!item.worn || dirtyColour) {
                    Button("Wear") { wear(item) }
                        .buttonStyle(MBPrimaryButtonStyle(size: .regular))
                        .accessibilityIdentifier("wardrobe-wear")
                } else if item.owned {
                    HStack(spacing: MB.Space.m) {
                        MBStatusPill(text: "Wearing", state: .ok)
                        if canTakeOff(item) { Button("Take off") { takeOff(item) }.buttonStyle(MBQuietButtonStyle(textOnly: true)) }
                    }
                } else {
                    Text(item.how).mbText(.caption, color: MB.inkSoft).multilineTextAlignment(.center)
                    lockedButton(item)
                }
            }
            .padding(.horizontal, MB.Space.page)
            .frame(maxWidth: .infinity)
        }
    }

    @ViewBuilder private func lockedButton(_ item: WardrobeItem) -> some View {
        switch item.source {
        case .store:
            Button("See in the Store") { StoreFocus.shared.target = "store-shelf"; store.openStore() }.buttonStyle(MBSecondaryButtonStyle(size: .regular))
        case .pass:
            Button("See the Season Pass") { store.openGoals(tab: .season) }.buttonStyle(MBSecondaryButtonStyle(size: .regular))
        case .boxes:
            Button("See boxes") { StoreFocus.shared.target = "store-boxes"; store.openStore() }.buttonStyle(MBSecondaryButtonStyle(size: .regular))
        case .other:
            EmptyView()
        }
    }

    private func canTakeOff(_ item: WardrobeItem) -> Bool {
        switch item.art {
        case .backdrop, .card, .flair: return true
        default: return false
        }
    }

    private func place() {
        let list: [WardrobeItem] = items
        let id: String? = list.first { (i: WardrobeItem) -> Bool in i.worn }?.id ?? list.first?.id
        landed = id
        centred = id
    }

    private func settle() {
        guard let id = centred, id != landed, let item = items.first(where: { (i: WardrobeItem) -> Bool in i.id == id }) else { return }
        landed = id
        MBHaptics.play(.select)
        switch item.art {
        case .outfit, .head:
            if item.worn { trialLook = nil } else { trialLook = shownLook.applying(item) }
        case .backdrop(let r):
            trial[cardKey] = nil
            trial[backdropKey] = item.worn ? nil : r.id
        case .card(let d):
            if item.worn { trial[cardKey] = nil; trial[backdropKey] = nil } else { trial[cardKey] = d.id; trial[backdropKey] = "" }
        case .flair(let r):
            trial[flairKey] = item.worn ? nil : r.id
        case .swatch:
            break
        }
        changeKey += 1
    }

    private func try_(look: AvatarLook) {
        trialLook = look == local.avatar ? nil : look
        changeKey += 1
    }

    private func stopTrying() {
        trial = [:]
        trialLook = nil
        changeKey += 1
        place()
    }

    private func wear(_ item: WardrobeItem) {
        switch item.art {
        case .outfit, .head:
            var next: AvatarLook = local.avatar.applying(item)
            if tab == .hair { next.hairColour = shownLook.hairColour }
            local.setAvatar(next)
            trialLook = nil
        case .backdrop:
            trial[backdropKey] = nil
            trial[cardKey] = nil
            season.equipAsking(item.id, pending: $pending)
        case .card:
            trial[backdropKey] = nil
            trial[cardKey] = nil
            season.unequip(.backdrop)
            season.equipProfileCardAsking(item.id, pending: $pending)
        case .flair:
            trial[flairKey] = nil
            season.equipAsking(item.id, pending: $pending)
        case .swatch:
            break
        }
    }

    private func takeOff(_ item: WardrobeItem) {
        switch item.art {
        case .backdrop: season.unequip(.backdrop)
        case .card: season.equipProfileCardAsking(nil, pending: $pending)
        case .flair: season.unequip(.richListFlair)
        default: break
        }
    }
}
