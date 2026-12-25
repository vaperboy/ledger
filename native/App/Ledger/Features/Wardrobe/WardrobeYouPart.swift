import SwiftUI
import GameCore
import Simulation

struct WardrobeYouPart: View {
    @Binding var pending: PendingAction?
    @Binding var tryOn: TryOnRequest?
    @Binding var tab: WardrobeTab
    @Binding var wanted: String?

    @Environment(GameStore.self) var store
    @ObservedObject private var season = SeasonModel.shared
    @ObservedObject private var avatars = AvatarModel.shared
    @ObservedObject private var local = ProfileLocal.shared
    private let session = StoreSession.shared
    @State private var summary: WardrobeSummary?
    @State private var pickedID: String?
    @State private var changeKey = 0
    @State private var trial: [String: String] = [:]
    @State private var trialLook: AvatarLook?
    @State private var renaming = false

    private let backdropKey: String = SeasonReward.Kind.backdrop.rawValue
    private let flairKey: String = SeasonReward.Kind.richListFlair.rawValue
    private let cardKey: String = SeasonPass.profileCardKey

    private var shownLook: AvatarLook { trialLook ?? local.avatar }
    private var trying: Bool { !trial.isEmpty || trialLook != nil }
    private var items: [WardrobeItem] { summary?.items(tab) ?? [] }
    private var swatches: [WardrobeItem] { summary?.swatches(tab) ?? [] }
    private var picked: WardrobeItem? { (items + swatches).first { (i: WardrobeItem) -> Bool in i.id == pickedID } }
    private var lookChanged: Bool { trialLook != nil && trialLook != local.avatar }

    private var buildKey: String {
        let equipped: String = season.pass.equipped.sorted { (a: (key: String, value: String), b: (key: String, value: String)) -> Bool in a.key < b.key }
            .map { (e: (key: String, value: String)) -> String in e.key + "=" + e.value }.joined(separator: ",")
        return "\(season.pass.owned.count)|\(equipped)|\(local.avatar.code)|\(session.state.cabinet.items.count)|\(shownLook.skin)"
    }

    var body: some View {
        LookEditor(item: tab == .name ? nil : picked, heading: tab == .name ? shownName : "", changed: lookChanged, canTakeOff: canTakeOff(picked), trying: trying,
                   onUse: { use() }, onBuy: { buy() }, onTakeOff: { takeOff() }, onStopTrying: { stopTrying() }) {
            preview
        } tabs: {
            MBSegmented(selection: $tab, items: WardrobeTab.allCases, title: { (t: WardrobeTab) -> String in t.rawValue }, style: .tabs, label: "Wardrobe items",
                        identifier: { (t: WardrobeTab) -> String in "wardrobe-tab-" + t.rawValue })
        } choices: {
            if tab == .name {
                nameSection
            } else {
                swatchRow
                if items.isEmpty {
                    MBEmptyState.nothingYet(title: tab == .flair ? "Emblems come from the rich list and the Season Pass." : "Nothing to try on here yet.")
                } else {
                    LookChoiceRow(items: items, pickedID: pickedID, onPick: { (i: WardrobeItem) in pick(i) })
                        .id(tab)
                }
            }
        }
        .usernameChange(isPresented: $renaming)
        .task {
            await session.load()
            if let e = store.engine { avatars.note(rank: e.playerRank.index, badges: e.goalOutfits, level: e.playerLevel.level) }
        }
        .task(id: buildKey) {
            summary = WardrobeSummary.make(local: local, season: season, avatars: avatars, cabinet: session.state.cabinet, look: shownLook)
            if let id = wanted { show(id) } else if picked == nil { place() }
        }
        .onChange(of: tab) { _, _ in place() }
    }

    private var shownName: String { local.shown(store.engine?.state.player.name ?? "") }

    @ViewBuilder private var preview: some View {
        if let e = store.engine {
            PlayerCardFace(data: PlayerCardData.mine(e, store: store, trial: trial, trialLook: trialLook), width: 200)
                .id(changeKey)
                .transition(.opacity)
                .animation(MBMotion.fade, value: changeKey)
                .accessibilityIdentifier("wardrobe-you-stage")
        }
    }

    private var nameSection: some View {
        Button { MBHaptics.play(.tick); renaming = true } label: { Text("Change username").frame(maxWidth: .infinity) }
            .buttonStyle(MBPrimaryButtonStyle(size: .large))
            .accessibilityIdentifier("wardrobe-username")
    }

    private var swatchRow: some View {
        HStack(spacing: MB.Space.s) {
            ForEach(swatches) { (s: WardrobeItem) in
                let on: Bool = pickedID == s.id
                Button { MBHaptics.play(.select); pickedID = s.id; try_(look: shownLook.applying(s)) } label: {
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
        .frame(maxWidth: .infinity)
    }

    private func canTakeOff(_ item: WardrobeItem?) -> Bool {
        guard let item else { return false }
        switch item.art {
        case .backdrop, .card, .flair: return true
        default: return false
        }
    }

    private func show(_ id: String) {
        wanted = nil
        guard let item = items.first(where: { (i: WardrobeItem) -> Bool in i.id == id }) else {
            if let swatch = swatches.first(where: { (i: WardrobeItem) -> Bool in i.id == id }) {
                pickedID = id
                try_(look: shownLook.applying(swatch))
            } else {
                place()
            }
            return
        }
        pick(item)
    }

    private func place() {
        trial = [:]
        trialLook = nil
        pickedID = items.first { (i: WardrobeItem) -> Bool in i.worn }?.id ?? items.first?.id
    }

    private func pick(_ item: WardrobeItem) {
        pickedID = item.id
        switch item.art {
        case .outfit, .head:
            trialLook = item.worn ? nil : shownLook.applying(item)
        case .backdrop(let r):
            trial[cardKey] = nil
            trial[backdropKey] = item.worn ? nil : r.id
        case .card(let d):
            if item.worn { trial[cardKey] = nil; trial[backdropKey] = nil } else { trial[cardKey] = d.id; trial[backdropKey] = "" }
        case .flair(let r):
            trial[flairKey] = item.worn ? nil : r.id
        default:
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

    private func buy() {
        guard let item = picked, let request = TryOnRequest(itemID: item.id) else { return }
        tryOn = request
    }

    private func use() {
        guard let item = picked else { return }
        switch item.art {
        case .outfit, .head, .swatch:
            local.setAvatar(shownLook)
            trialLook = nil
        case .backdrop:
            trial[backdropKey] = nil
            trial[cardKey] = nil
            _ = season.equip(item.id)
        case .card:
            trial[backdropKey] = nil
            trial[cardKey] = nil
            season.unequip(.backdrop)
            _ = season.equipProfileCard(item.id)
        case .flair:
            trial[flairKey] = nil
            _ = season.equip(item.id)
        default:
            break
        }
        changeKey += 1
    }

    private func takeOff() {
        guard let item = picked else { return }
        switch item.art {
        case .backdrop: season.unequip(.backdrop)
        case .card: _ = season.equipProfileCard(nil)
        case .flair: season.unequip(.richListFlair)
        default: break
        }
    }
}
