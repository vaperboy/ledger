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
    static let stays = "If you leave, they stay in the building and you get no money back."
    static let onlyLooks = "Only looks. It never earns more than another roof."
    static let asBuilt = "As built"
    static let noPlaceTitle = "Your place"
    static let worksFromHome = "This business works from home. Rent a place to choose how it looks."
    static let noPlaceYet = "This business has no place yet."
    static let needsPlace = "Needs a rented place"
    static let neverPlace = "No place"
    static let findPlace = "Find a place"
    static let onlyLookChanges = "Only the look changes."

    static func wallsHeadline(trying: String?) -> String {
        guard let trying else { return "These are the walls as built." }
        return "You are trying \(trying.lowercased()) walls."
    }

    static func seasonHeadline(_ scene: PremisesScene, trade: String) -> String {
        let when: String
        switch scene {
        case .day: when = "by day"
        case .evening: when = "in the evening"
        case .winter: when = "in winter"
        case .holidays: when = "in the holidays"
        }
        return "This is your \(trade.isEmpty ? "place" : trade.lowercased()) \(when)."
    }

    static func emptyLine(_ summary: BuildingLookSummary?) -> String { summary?.atHome == true ? worksFromHome : noPlaceYet }

    static func tileNote(_ e: GameEngine, companyID: Int) -> String {
        if e.premisesLookRead(companyID: companyID) != nil { return "" }
        return BuildingLookSummary.canRent(e, companyID: companyID) ? needsPlace : neverPlace
    }

    static func slotTitle(_ slot: PremisesLookSlot) -> String {
        switch slot {
        case .wall: return "Walls"
        case .roof: return "Roof"
        case .tables: return "Tables"
        case .plants: return "Plants"
        case .lights: return "Lights"
        case .lawn: return "Lawn"
        case .trees: return "Trees"
        case .fence: return "Fence"
        case .sign: return "Sign"
        }
    }

    static func sceneTitle(_ scene: PremisesScene) -> String {
        switch scene {
        case .day: return "Day"
        case .evening: return "Evening"
        case .winter: return "Winter"
        case .holidays: return "Holidays"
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

    static let fromBoxes = "From boxes"

    static func styleLine(owned: Bool, gold: Int?) -> String {
        if owned { return "Yours" }
        guard let gold else { return fromBoxes }
        return "\(gold) gold"
    }

    static func buy(_ slot: PremisesLookSlot, special: Bool, price: String) -> String {
        if special { return "Get for \(price)" }
        switch slot {
        case .wall: return "Paint for \(price)"
        case .roof: return "Build for \(price)"
        case .tables, .plants, .lights, .lawn, .trees, .fence, .sign: return "Buy for \(price)"
        }
    }
}

struct BuildingLookSummary: ScreenSummary {
    var name: String
    var read: PremisesLookRead?
    var base: PremisesArtBase?
    var cash: Double
    var currency: Currency
    var atHome: Bool
    var canRent: Bool

    var offersPlace: Bool { read == nil && canRent }

    static func canRent(_ e: GameEngine, companyID: Int) -> Bool {
        guard let co = e.state.company(companyID), let bd = e.data.catalog[co.type] else { return false }
        return PlaceMarket.placeKind(co, bd) != nil
    }

    static func make(_ e: GameEngine, companyID: Int) -> BuildingLookSummary? {
        guard let co = e.state.company(companyID) else { return nil }
        let read: PremisesLookRead? = e.premisesLookRead(companyID: companyID)
        let base: PremisesArtBase? = read.flatMap { PremisesArt.base(e, companyID: companyID, building: $0.building, country: $0.country) }
        return BuildingLookSummary(name: co.name, read: read, base: base, cash: e.state.cash, currency: e.currency(for: co),
                                   atHome: e.isWorkingFromHome(companyID: companyID), canRent: canRent(e, companyID: companyID))
    }
}

struct CompanyBuildingLookPage: View {
    @Environment(GameStore.self) private var store
    var companyID: Int

    private let part: BuildingLookPart
    @State private var outside: PremisesLookSlot = .roof
    @State private var picked: String?
    @State private var scene: PremisesScene?
    @State private var autoLights: Bool?
    @State private var followSeason: Bool?
    @State private var pending: PendingAction?
    @State private var shortOfGold = false
    @State private var showPacks = false
    @State private var shortNeed = 0

    init(companyID: Int, part: BuildingLookPart) {
        self.companyID = companyID
        self.part = part
    }

    var body: some View {
        let summary: BuildingLookSummary? = store.summary("buildingLook.\(companyID)") { BuildingLookSummary.make($0, companyID: companyID) } ?? nil
        content(summary)
            .modifier(CompanyColours(companyID: companyID))
            .mbConfirm($pending)
            .goldPacksPage(isPresented: $showPacks)
            .mbSheet(isPresented: $shortOfGold, title: "Not enough gold", detent: .page) {
                ShortOfGoldCard(needed: shortNeed, onPacks: { shortOfGold = false; StorePurchase.afterPopup { showPacks = true } })
            }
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
            .mbScreen(title: shownPart.title, subtitle: s.name, trailing: {
                if let use = readyToUse(read, base, composer, part: shownPart, oneDesign: oneDesign) {
                    Button("Use it", action: use)
                        .buttonStyle(MBQuietButtonStyle(textOnly: true))
                        .accessibilityIdentifier("building-look-use")
                }
            })
            .onChange(of: outside) { _, _ in picked = nil }
        } else {
            BusinessPlacePage(companyID: companyID)
        }
    }

    private static func outsideSlots(oneDesign: Bool) -> [PremisesLookSlot] { oneDesign ? [.tables, .plants, .lights] : [.roof, .tables, .plants, .lights] }

    private func shownSlot(_ part: BuildingLookPart, oneDesign: Bool) -> PremisesLookSlot {
        switch part {
        case .walls: return .wall
        case .outside:
            let slots: [PremisesLookSlot] = Self.outsideSlots(oneDesign: oneDesign)
            return slots.contains(outside) ? outside : slots[0]
        case .season, .styles: return .roof
        }
    }

    private func readyToUse(_ read: PremisesLookRead, _ base: PremisesArtBase, _ composer: BuildingComposer, part: BuildingLookPart, oneDesign: Bool) -> (() -> Void)? {
        if part == .season { return seasonChanged(read) ? { keepSeason(read) } : nil }
        let slot: PremisesLookSlot = shownSlot(part, oneDesign: oneDesign)
        guard let picked, picked != read.look.chosen[slot.rawValue] ?? "" else { return nil }
        guard !picked.isEmpty else { return { clear(slot) } }
        guard let choice = options(read, base, composer, slot: slot, special: part == .styles).first(where: { (c: PremisesLookChoice) -> Bool in c.id == picked }),
              owns(choice) else { return nil }
        return { use(choice.id, styles: choice.item.isSpecial ? [choice.id] : []) }
    }

    private func clear(_ slot: PremisesLookSlot) {
        let id: Int = companyID
        _ = store.act { (e: inout GameEngine) -> SettingResult in e.clearPremisesLook(companyID: id, slot: slot) }
        picked = nil
    }

    private func seasonChanged(_ read: PremisesLookRead) -> Bool {
        (scene ?? read.look.scene) != read.look.scene || (autoLights ?? read.look.autoLights) != read.look.autoLights
            || (followSeason ?? read.look.followSeason) != read.look.followSeason
    }

    private func keepSeason(_ read: PremisesLookRead) {
        let id: Int = companyID
        let shownScene: PremisesScene = scene ?? read.look.scene
        let lights: Bool = autoLights ?? read.look.autoLights
        let season: Bool = followSeason ?? read.look.followSeason
        _ = store.act { (e: inout GameEngine) -> SettingResult in e.setPremisesScene(companyID: id, scene: shownScene, autoLights: lights, followSeason: season) }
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
        case .tables: shown.tables = item
        case .plants: shown.plants = item
        case .lights: shown.lights = item
        case .lawn, .trees, .fence, .sign: break
        }
    }

    private var tradeName: String {
        guard let e = store.engine, let co = e.state.company(companyID) else { return "" }
        return e.data.catalog[co.type]?.name ?? ""
    }

    private func headline(_ title: String, _ detail: String) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xxs) {
            Text(title).mbText(.pageTitle, color: MB.ink).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
            if !detail.isEmpty { Text(detail).mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var month: Int { GameCalendar.month(week: store.engine?.state.week ?? 0) }

    private func preview(_ base: PremisesArtBase, _ composer: BuildingComposer, _ shown: PremisesLookShown, scene: PremisesScene, height: CGFloat) -> some View {
        let art: ArtShape = PremisesArt.shape(base, shown: shown, composer: composer, month: month)
        let dim: Bool = scene == .evening
        return BuildingPicture(art: art, height: height)
            .saturation(dim ? 0.85 : scene == .winter ? 0.6 : 1)
            .brightness(dim ? -0.18 : scene == .winter ? 0.05 : 0)
            .overlay { if dim { PremisesGlow(art: art) } }
    }

    private func gold(_ id: String) -> Int? {
        guard let c = GoldCosmetics.cosmetic(id), c.source == .store else { return nil }
        return StoreRotation.price(c)
    }

    private func owns(_ c: PremisesLookChoice) -> Bool { c.item.isSpecial ? SeasonModel.shared.owns(c.id) : c.owned }

    private func options(_ read: PremisesLookRead, _ base: PremisesArtBase, _ composer: BuildingComposer, slot: PremisesLookSlot, special: Bool) -> [PremisesLookChoice] {
        let family: String = PremisesArt.family(base, composer: composer)
        return read.choices.filter { (c: PremisesLookChoice) -> Bool in
            guard c.item.slot == slot else { return false }
            if slot == .wall { return c.item.family == family }
            return c.item.isSpecial == special
        }
    }

    @ViewBuilder private func outsidePart(_ s: BuildingLookSummary, _ read: PremisesLookRead, _ base: PremisesArtBase, _ composer: BuildingComposer, oneDesign: Bool) -> some View {
        let slots: [PremisesLookSlot] = Self.outsideSlots(oneDesign: oneDesign)
        let slot: PremisesLookSlot = shownSlot(.outside, oneDesign: oneDesign)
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
            if slot == .wall && selected != chosen {
                headline(BuildingLookText.wallsHeadline(trying: choice?.item.name), BuildingLookText.onlyLookChanges)
            }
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
                        tile(base, composer, read, item: c.item, slot: slot, title: c.item.name, line: c.item.isSpecial ? BuildingLookText.styleLine(owned: owns(c), gold: gold(c.id)) : BuildingLookText.line(c, currency: s.currency),
                             on: selected == c.id)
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
        return LookChoiceTile(title: title, line: line, on: on, identifier: "building-look-item-" + (item?.id ?? "asbuilt"), action: {
            picked = item?.id ?? ""
        }) { preview(base, composer, shown, scene: .day, height: 80) }
    }

    @ViewBuilder private func actions(_ s: BuildingLookSummary, _ read: PremisesLookRead, slot: PremisesLookSlot, special: Bool,
                                      choice: PremisesLookChoice?, selected: String, chosen: String) -> some View {
        let owned: Bool = choice.map(owns) ?? true
        let price: Int? = special ? choice.flatMap { gold($0.id) } : nil
        let money: String = choice.map { s.currency.compact($0.price) } ?? ""
        let short: Bool = !special && !owned && s.cash < (choice?.price ?? 0)
        let locked: Bool = special && !owned && price == nil
        let shownPrice: String = special ? price.map { "\($0) gold" } ?? "" : money
        let title: String = owned ? "Use it" : locked ? BuildingLookText.fromBoxes : BuildingLookText.buy(slot, special: special, price: shownPrice)
        VStack(spacing: MB.Space.s) {
            if read.rented {
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text("Upgrades stay with the landlord").mbText(.bodyStrong, color: MB.caution)
                    let spent: Double = store.engine?.state.buildingSpend(read.building) ?? 0
                    Text(BuildingLookText.stays + (spent > 0 ? " Spent here so far: \(s.currency.compact(spent))." : "")).mbText(.caption, color: MB.ink)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(MB.Space.m)
                .mbCard()
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("building-look-stays")
            }
            if short {
                Text("Not enough cash.").mbText(.caption, color: MB.caution)
            }
            HStack(spacing: MB.Space.m) {
                if special {
                    Button("See it on the map") {
                        if let place = read.placeID { store.showOnMap(offerID: place) }
                    }
                    .buttonStyle(MBSecondaryButtonStyle(size: .large))
                    .disabled(read.placeID == nil)
                    .accessibilityIdentifier("building-look-map")
                } else {
                    Button("Undo") { picked = nil }
                        .buttonStyle(MBSecondaryButtonStyle(size: .large))
                        .disabled(selected == chosen)
                        .accessibilityIdentifier("building-look-undo")
                }
                Button(title) { take(s, read, slot: slot, choice: choice) }
                    .buttonStyle(MBPrimaryButtonStyle())
                    .disabled(selected == chosen || short || locked)
                    .accessibilityIdentifier("building-look-buy")
            }
        }
    }

    private func use(_ itemID: String, styles: Set<String>) {
        let id: Int = companyID
        _ = store.act { (e: inout GameEngine) -> SettingResult in e.usePremisesLook(companyID: id, itemID: itemID, styles: styles) }
        picked = nil
    }

    private func take(_ s: BuildingLookSummary, _ read: PremisesLookRead, slot: PremisesLookSlot, choice: PremisesLookChoice?) {
        guard let choice else {
            clear(slot)
            return
        }
        let itemID: String = choice.id
        if choice.item.isSpecial {
            if owns(choice) {
                use(itemID, styles: [itemID])
            } else if let cosmetic = GoldCosmetics.cosmetic(itemID) {
                StorePurchase.ask(.cosmetic(cosmetic), pending: $pending, onShort: { (price: Int) in shortNeed = price; shortOfGold = true }, then: { (done: Bool) in
                    if done { use(itemID, styles: [itemID]) }
                })
            }
        } else if choice.owned {
            use(itemID, styles: [])
        } else {
            pending = PendingAction(title: choice.item.name, message: read.rented ? BuildingLookText.stays : "", button: BuildingLookText.buy(slot, special: false, price: s.currency.compact(choice.price)),
                                    alwaysAsk: read.rented, amount: choice.price, currency: s.currency, run: { use(itemID, styles: []) })
        }
    }

    @ViewBuilder private func seasonPart(_ read: PremisesLookRead, _ base: PremisesArtBase, _ composer: BuildingComposer) -> some View {
        let shownScene: PremisesScene = scene ?? read.look.scene
        let lights: Bool = autoLights ?? read.look.autoLights
        let season: Bool = followSeason ?? read.look.followSeason
        let shown: PremisesLookShown = {
            var next: PremisesLookShown = standing(read)
            next.scene = shownScene
            next.followSeason = season && (shownScene == .day || shownScene == .evening)
            return next
        }()
        if shownScene != read.look.scene { headline(BuildingLookText.seasonHeadline(shownScene, trade: tradeName), "") }
        preview(base, composer, shown, scene: shownScene, height: 300)
        MBSegmented(selection: Binding<PremisesScene>(get: { shownScene }, set: { (v: PremisesScene) in scene = v }), items: PremisesScene.allCases,
                    title: { (x: PremisesScene) -> String in BuildingLookText.sceneTitle(x) }, label: "Look at",
                    identifier: { (x: PremisesScene) -> String in "building-look-scene-" + x.rawValue })
        VStack(spacing: 0) {
            MBRow(title: "Lights go on by themselves", subtitle: store.engine?.sunsetTime().map { (at: String) -> String in "At sunset in your city, about " + at } ?? "In the evening", leading: {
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
        Button("Keep it like this") { keepSeason(read) }
        .buttonStyle(MBPrimaryButtonStyle())
        .disabled(!seasonChanged(read))
        .accessibilityIdentifier("building-look-keep")
    }
}

struct LookChoiceTile<Picture: View>: View {
    var title: String
    var line: String
    var on: Bool
    var identifier: String
    var action: () -> Void
    @ViewBuilder var picture: () -> Picture

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: MB.Radius.slot, style: .continuous)
        Button {
            MBHaptics.play(.select)
            action()
        } label: {
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                picture()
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
        .accessibilityIdentifier(identifier)
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
    }
}
