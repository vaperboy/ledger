import SwiftUI
import GameCore
import Countries
import Simulation
import Businesses

enum BuildingLookPart: String, CaseIterable, Hashable {
    case walls = "Walls", outside = "Outside", season = "Season", styles = "Styles"

    var title: String {
        switch self {
        case .walls: return "Walls"
        case .outside: return "Roof and outside"
        case .season: return "Season and night"
        case .styles: return "Styles"
        }
    }
}

enum BuildingLookText {
    static let stays = "It stays with the building when you leave."
    static let onlyLooks = "Only looks. It never earns more than another roof."
    static let asBuilt = "As built"

    static func slotTitle(_ slot: PremisesLookSlot) -> String {
        switch slot {
        case .wall: return "Walls"
        case .roof: return "Roof"
        case .plants: return "Plants"
        case .lights: return "Lights"
        }
    }

    static func sceneTitle(_ scene: PremisesScene) -> String {
        switch scene {
        case .day: return "Day"
        case .evening: return "Evening"
        case .winter: return "Winter"
        }
    }

    static func line(_ choice: PremisesLookChoice, currency: Currency) -> String {
        if choice.weeksLeft > 0 { return choice.weeksLeft == 1 ? "Ready in 1 week" : "Ready in \(choice.weeksLeft) weeks" }
        if choice.owned { return "Yours" }
        if choice.seats > 0 { return "\(choice.seats) more seats" }
        if (choice.item.powerCut ?? 0) > 0 { return "Less power" }
        if choice.item.slot == .roof && !choice.item.isSpecial { return "Looks only" }
        return currency.compact(choice.price)
    }

    static func buy(_ slot: PremisesLookSlot, special: Bool, price: String) -> String {
        if special { return "Get for \(price)" }
        switch slot {
        case .wall: return "Paint for \(price)"
        case .roof: return "Build for \(price)"
        case .plants, .lights: return "Buy for \(price)"
        }
    }
}

struct BuildingLookSummary: ScreenSummary {
    var name: String
    var read: PremisesLookRead?
    var base: PremisesArtBase?
    var cash: Double
    var currency: Currency

    static func make(_ e: GameEngine, companyID: Int) -> BuildingLookSummary? {
        guard let co = e.state.company(companyID) else { return nil }
        let read: PremisesLookRead? = e.premisesLookRead(companyID: companyID)
        let base: PremisesArtBase? = read.flatMap { PremisesArt.base(e, companyID: companyID, building: $0.building, country: $0.country) }
        return BuildingLookSummary(name: co.name, read: read, base: base, cash: e.state.cash, currency: e.currency(for: co))
    }
}

struct CompanyBuildingLookPage: View {
    @Environment(GameStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    var companyID: Int

    @State private var part: BuildingLookPart
    @State private var outside: PremisesLookSlot = .roof
    @State private var picked: String?
    @State private var scene: PremisesScene?
    @State private var autoLights: Bool?
    @State private var followSeason: Bool?
    @State private var pending: PendingAction?

    init(companyID: Int, part: BuildingLookPart = .walls) {
        self.companyID = companyID
        _part = State(initialValue: part)
    }

    var body: some View {
        let summary: BuildingLookSummary? = store.summary("buildingLook.\(companyID)") { BuildingLookSummary.make($0, companyID: companyID) } ?? nil
        content(summary)
            .modifier(CompanyColours(companyID: companyID))
            .mbConfirm($pending)
    }

    @ViewBuilder private func content(_ summary: BuildingLookSummary?) -> some View {
        if let s = summary, let read = s.read, let base = s.base, let composer = BuildingComposer.bundled {
            let oneDesign: Bool = PremisesArt.oneDesign(base, composer: composer)
            let parts: [BuildingLookPart] = oneDesign ? [.outside, .season] : BuildingLookPart.allCases
            let shownPart: BuildingLookPart = parts.contains(part) ? part : parts[0]
            MBScroll {
                VStack(spacing: MB.Space.l) {
                    switch shownPart {
                    case .walls: shop(s, read, base, composer, slot: .wall, special: false)
                    case .outside: outsidePart(s, read, base, composer, oneDesign: oneDesign)
                    case .season: seasonPart(read, base, composer)
                    case .styles: shop(s, read, base, composer, slot: .roof, special: true)
                    }
                }
            }
            .mbScreen(title: shownPart.title, subtitle: s.name, pinned: {
                MBSegmented(selection: $part, items: parts, title: { (p: BuildingLookPart) -> String in p.rawValue }, label: "Building",
                            identifier: { (p: BuildingLookPart) -> String in "building-look-" + p.rawValue.lowercased() })
                    .padding(.horizontal, MB.Space.page)
            }, trailing: { EmptyView() })
            .onChange(of: part) { _, _ in picked = nil }
            .onChange(of: outside) { _, _ in picked = nil }
        } else {
            MBEmptyState.nothingFound(title: "This business has no building yet.", actionTitle: "Back") { dismiss() }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .mbScreen(title: "Building", subtitle: summary?.name ?? "")
        }
    }

    private func standing(_ read: PremisesLookRead) -> PremisesLookShown {
        var shown = PremisesLookShown(look: read.look, week: store.engine?.state.week ?? 0)
        for slot in PremisesLookSlot.allCases {
            if let id = read.look.chosen[slot.rawValue] { apply(PremisesLooks.item(id), slot: slot, to: &shown) }
        }
        return shown
    }

    private func apply(_ item: PremisesLookItem?, slot: PremisesLookSlot, to shown: inout PremisesLookShown) {
        switch slot {
        case .wall: shown.wall = item
        case .roof: shown.roof = item
        case .plants: shown.plants = item
        case .lights: shown.lights = item
        }
    }

    private func preview(_ base: PremisesArtBase, _ composer: BuildingComposer, _ shown: PremisesLookShown, scene: PremisesScene, height: CGFloat) -> some View {
        BuildingPicture(art: PremisesArt.shape(base, shown: shown, composer: composer), height: height)
            .saturation(scene == .day ? 1 : scene == .winter ? 0.6 : 0.85)
            .brightness(scene == .day ? 0 : scene == .winter ? 0.05 : -0.18)
    }

    private func options(_ read: PremisesLookRead, _ base: PremisesArtBase, _ composer: BuildingComposer, slot: PremisesLookSlot, special: Bool) -> [PremisesLookChoice] {
        let family: String = PremisesArt.family(base, composer: composer)
        return read.choices.filter { (c: PremisesLookChoice) -> Bool in
            guard c.item.slot == slot else { return false }
            if slot == .wall { return c.item.family == family }
            return c.item.isSpecial == special
        }
    }

    @ViewBuilder private func outsidePart(_ s: BuildingLookSummary, _ read: PremisesLookRead, _ base: PremisesArtBase, _ composer: BuildingComposer, oneDesign: Bool) -> some View {
        let slots: [PremisesLookSlot] = oneDesign ? [.plants, .lights] : [.roof, .plants, .lights]
        let slot: PremisesLookSlot = slots.contains(outside) ? outside : slots[0]
        shop(s, read, base, composer, slot: slot, special: false) {
            MBSegmented(selection: $outside, items: slots, title: { (x: PremisesLookSlot) -> String in BuildingLookText.slotTitle(x) }, label: "Outside",
                        identifier: { (x: PremisesLookSlot) -> String in "building-look-slot-" + x.rawValue })
        }
    }

    private func shop(_ s: BuildingLookSummary, _ read: PremisesLookRead, _ base: PremisesArtBase, _ composer: BuildingComposer,
                      slot: PremisesLookSlot, special: Bool) -> some View {
        shop(s, read, base, composer, slot: slot, special: special) { EmptyView() }
    }

    private func shop<Tabs: View>(_ s: BuildingLookSummary, _ read: PremisesLookRead, _ base: PremisesArtBase, _ composer: BuildingComposer,
                                  slot: PremisesLookSlot, special: Bool, @ViewBuilder tabs: () -> Tabs) -> some View {
        let list: [PremisesLookChoice] = options(read, base, composer, slot: slot, special: special)
        let chosen: String = read.look.chosen[slot.rawValue] ?? ""
        let selected: String = picked ?? (special && !list.contains { $0.id == chosen } ? list.first?.id ?? "" : chosen)
        let choice: PremisesLookChoice? = list.first { $0.id == selected }
        var shown: PremisesLookShown = standing(read)
        apply(choice?.item, slot: slot, to: &shown)
        return VStack(spacing: MB.Space.l) {
            preview(base, composer, shown, scene: .day, height: 300)
            tabs()
            if special, let choice {
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(choice.item.name).mbText(.momentTitle).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
                    Text(BuildingLookText.onlyLooks).mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            ScrollView(.horizontal) {
                LazyHStack(alignment: .top, spacing: MB.Space.m) {
                    if !special {
                        tile(base, composer, read, item: nil, slot: slot, title: BuildingLookText.asBuilt, line: "Yours", on: selected.isEmpty)
                    }
                    ForEach(list) { (c: PremisesLookChoice) in
                        tile(base, composer, read, item: c.item, slot: slot, title: c.item.name, line: BuildingLookText.line(c, currency: s.currency), on: selected == c.id)
                    }
                }
                .padding(.vertical, MB.Space.xxs)
            }
            .scrollIndicators(.hidden)
            actions(s, read, slot: slot, special: special, choice: choice, selected: selected, chosen: chosen)
        }
    }

    private func tile(_ base: PremisesArtBase, _ composer: BuildingComposer, _ read: PremisesLookRead, item: PremisesLookItem?, slot: PremisesLookSlot,
                      title: String, line: String, on: Bool) -> some View {
        var shown: PremisesLookShown = standing(read)
        apply(item, slot: slot, to: &shown)
        let shape = RoundedRectangle(cornerRadius: MB.Radius.slot, style: .continuous)
        return Button {
            MBHaptics.play(.select)
            picked = item?.id ?? ""
        } label: {
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                preview(base, composer, shown, scene: .day, height: 80)
                    .padding(MB.Space.xs)
                    .frame(width: 96, height: 96)
                    .mbFixedWell()
                    .overlay(shape.strokeBorder(on ? MB.brass : .clear, lineWidth: MB.Stroke.icon))
                Text(title).mbText(.name).lineLimit(2)
                Text(line).mbText(.caption, color: MB.inkSoft).lineLimit(2)
            }
            .frame(width: 96, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(MBScalePressStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(title), \(line)")
        .accessibilityIdentifier("building-look-item-" + (item?.id ?? "asbuilt"))
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
    }

    @ViewBuilder private func actions(_ s: BuildingLookSummary, _ read: PremisesLookRead, slot: PremisesLookSlot, special: Bool,
                                      choice: PremisesLookChoice?, selected: String, chosen: String) -> some View {
        let owned: Bool = choice?.owned ?? true
        let price: String = choice.map { s.currency.compact($0.price) } ?? ""
        let short: Bool = !owned && s.cash < (choice?.price ?? 0)
        let title: String = owned ? "Use it" : BuildingLookText.buy(slot, special: special, price: price)
        VStack(spacing: MB.Space.s) {
            if read.rented && !owned {
                Text(BuildingLookText.stays).mbText(.caption, color: MB.inkSoft).multilineTextAlignment(.center)
            }
            if short {
                Text("Not enough cash.").mbText(.caption, color: MB.caution)
            }
            HStack(spacing: MB.Space.m) {
                if special {
                    Button("See it on the map") { store.tab = .build }
                        .buttonStyle(MBSecondaryButtonStyle(size: .large))
                        .accessibilityIdentifier("building-look-map")
                } else {
                    Button("Undo") { picked = nil }
                        .buttonStyle(MBSecondaryButtonStyle(size: .large))
                        .disabled(selected == chosen)
                        .accessibilityIdentifier("building-look-undo")
                }
                Button(title) { take(s, read, slot: slot, choice: choice) }
                    .buttonStyle(MBPrimaryButtonStyle())
                    .disabled(selected == chosen || short)
                    .accessibilityIdentifier("building-look-buy")
            }
        }
    }

    private func take(_ s: BuildingLookSummary, _ read: PremisesLookRead, slot: PremisesLookSlot, choice: PremisesLookChoice?) {
        let id: Int = companyID
        guard let choice else {
            _ = store.act { (e: inout GameEngine) -> SettingResult in e.clearPremisesLook(companyID: id, slot: slot) }
            picked = nil
            return
        }
        let itemID: String = choice.id
        let run: () -> Void = {
            _ = store.act { (e: inout GameEngine) -> SettingResult in e.usePremisesLook(companyID: id, itemID: itemID) }
            picked = nil
        }
        if choice.owned {
            run()
        } else {
            pending = PendingAction(title: choice.item.name, message: read.rented ? BuildingLookText.stays : "", button: BuildingLookText.buy(slot, special: choice.item.isSpecial, price: s.currency.compact(choice.price)),
                                    alwaysAsk: read.rented, amount: choice.price, currency: s.currency, run: run)
        }
    }

    @ViewBuilder private func seasonPart(_ read: PremisesLookRead, _ base: PremisesArtBase, _ composer: BuildingComposer) -> some View {
        let shownScene: PremisesScene = scene ?? read.look.scene
        let lights: Bool = autoLights ?? read.look.autoLights
        let season: Bool = followSeason ?? read.look.followSeason
        let changed: Bool = shownScene != read.look.scene || lights != read.look.autoLights || season != read.look.followSeason
        preview(base, composer, standing(read), scene: shownScene, height: 300)
        MBSegmented(selection: Binding<PremisesScene>(get: { shownScene }, set: { (v: PremisesScene) in scene = v }), items: PremisesScene.allCases,
                    title: { (x: PremisesScene) -> String in BuildingLookText.sceneTitle(x) }, label: "Look at",
                    identifier: { (x: PremisesScene) -> String in "building-look-scene-" + x.rawValue })
        VStack(spacing: 0) {
            MBRow(title: "Lights go on by themselves", subtitle: "In the evening", leading: {
                MBIconView(.sun, size: MB.Icon.m, color: MB.brass)
            }, trailing: {
                MBSwitch(isOn: Binding<Bool>(get: { lights }, set: { (v: Bool) in autoLights = v }), label: "Lights go on by themselves")
            })
            MBHairline()
            MBRow(title: "Follow the season", subtitle: "Winter looks in winter", leading: {
                MBIconView(.snow, size: MB.Icon.m, color: MB.brass)
            }, trailing: {
                MBSwitch(isOn: Binding<Bool>(get: { season }, set: { (v: Bool) in followSeason = v }), label: "Follow the season")
            })
        }
        Button("Keep it like this") {
            let id: Int = companyID
            _ = store.act { (e: inout GameEngine) -> SettingResult in e.setPremisesScene(companyID: id, scene: shownScene, autoLights: lights, followSeason: season) }
        }
        .buttonStyle(MBPrimaryButtonStyle())
        .disabled(!changed)
        .accessibilityIdentifier("building-look-keep")
    }
}
