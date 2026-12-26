import SwiftUI
import GameCore
import Businesses
import Countries
import Property
import Simulation

struct BuildingStylePage: View {
    var placeID: String
    @Environment(GameStore.self) private var store
    @State private var chosen: String?
    @State private var architectChosen: String?
    @State private var sending = false
    @State private var pending: PendingAction?

    private let columns: [GridItem] = Array(repeating: GridItem(.flexible(), spacing: MB.Space.s, alignment: .top), count: 3)

    var body: some View {
        let read: BuildingFloorsRead? = store.engine?.buildingFloors(placeID: placeID)
        MBScroll {
            if let read {
                content(read)
                    .padding(.horizontal, MB.Space.page)
            } else {
                MBEmptyState.nothingYet(title: "You no longer own this building.")
            }
        }
        .mbScreen(title: "Style", subtitle: read.map { "\($0.address), \($0.floors) \($0.floors == 1 ? "floor" : "floors")" } ?? "")
        .mbConfirm($pending)
        .accessibilityIdentifier("building-style")
    }

    private func content(_ read: BuildingFloorsRead) -> some View {
        let styles: [CityTuning.Style] = CityTuning.bundled.styles(country: read.country)
        let now: String = store.ownBuildingStyle(read)
        let shown: CityTuning.Style? = styles.first { $0.id == (chosen ?? now) } ?? styles.first
        let country: String = store.engine?.data.countries.resolve(read.country, orHome: read.country).name ?? read.country
        let everyStyle: Bool = store.engine?.showsBuildingStyles(of: read.ref) == true
        let special: [PremisesLookItem] = PremisesLooks.items.filter { (i: PremisesLookItem) -> Bool in
            i.isSpecial && i.fits(country: read.country) && (everyStyle || SeasonModel.shared.owns(i.id))
        }
        return VStack(alignment: .leading, spacing: MB.Space.m) {
            if let art = store.ownBuildingArt(read, floors: read.floors, style: shown?.id) { BuildingPicture(art: art, height: 170) }
            if everyStyle {
                heading("Typical for \(country)", "Free with the work")
                LazyVGrid(columns: columns, alignment: .leading, spacing: MB.Space.s) {
                    ForEach(styles, id: \.id) { (s: CityTuning.Style) in tile(read, s, selected: s.id == shown?.id) }
                }
            }
            if !special.isEmpty {
                heading("Architect styles, made for \(country)", "Gold")
                LazyVGrid(columns: columns, alignment: .leading, spacing: MB.Space.s) {
                    ForEach(special) { (item: PremisesLookItem) in architect(read, item) }
                }
            }
            if let picked = special.first(where: { $0.id == architectChosen }) {
                let state: ArchitectState = ArchitectState.of(owned: SeasonModel.shared.owns(picked.id), gold: GoldCosmetics.cosmetic(picked.id)?.price)
                Button(state.button(picked.name)) { wear(read, picked) }
                    .buttonStyle(BuildButtonStyle())
                    .disabled(state == .locked)
                    .accessibilityIdentifier("style-architect-use")
            } else if everyStyle, let shown {
                Button("Use \(shown.name)") { use(shown) }
                    .buttonStyle(BuildButtonStyle())
                    .disabled(sending || shown.id == now || (shown.floorsMax ?? 1000) < read.floors)
                    .accessibilityIdentifier("style-use")
            }
        }
    }

    private func heading(_ title: String, _ trailing: String) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title).mbFace(14, 800, MB.ink)
            Spacer(minLength: MB.Space.s)
            Text(trailing).mbFace(12, 500, MB.inkSoft)
        }
    }

    private func tile(_ read: BuildingFloorsRead, _ s: CityTuning.Style, selected: Bool) -> some View {
        let low: Bool = (s.floorsMax ?? 1000) < read.floors
        return Button { chosen = s.id } label: {
            VStack(alignment: .leading, spacing: MB.Space.xs) {
                if let art = store.ownBuildingArt(read, floors: min(read.floors, s.floorsMax ?? read.floors), style: s.id) { BuildingPicture(art: art, height: 80) }
                Text(s.name).mbFace(12, 700, MB.ink).lineLimit(2).minimumScaleFactor(0.8)
                Text(low ? "Max \(s.floorsMax ?? 0), too low" : "Up to \(s.floorsMax ?? read.floors) floors").mbFace(11, 600, MB.inkSoft).lineLimit(1).minimumScaleFactor(0.8)
            }
            .padding(MB.Space.xs)
            .frame(maxWidth: .infinity, alignment: .leading)
            .mbCard()
            .overlay(RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous).strokeBorder(MB.brass, lineWidth: selected ? MB.Stroke.rim : 0))
            .opacity(low ? 0.6 : 1)
            .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
        .accessibilityIdentifier("style-\(s.id)")
    }

    private func company(_ read: BuildingFloorsRead) -> Int? { store.engine?.state.holdings.record(read.ref)?.usedBy }

    private func picture(_ read: BuildingFloorsRead, _ item: PremisesLookItem) -> ArtShape? {
        guard let id = company(read), let e = store.engine, let composer = BuildingComposer.bundled,
              let base = PremisesArt.base(e, companyID: id, building: read.ref, country: read.country),
              let record = e.state.holdings.record(read.ref) else { return nil }
        var look: PremisesLook = PremisesLooks.look(record)
        look.chosen[item.slot.rawValue] = item.id
        look.ready[item.id] = nil
        return PremisesArt.shape(base, shown: PremisesLookShown(look: look, week: e.state.week), composer: composer, month: GameCalendar.month(week: e.state.week))
    }

    private func architect(_ read: BuildingFloorsRead, _ item: PremisesLookItem) -> some View {
        let state: ArchitectState = ArchitectState.of(owned: SeasonModel.shared.owns(item.id), gold: GoldCosmetics.cosmetic(item.id)?.price)
        return Button {
            if company(read) != nil {
                architectChosen = item.id
            } else {
                store.show("Architect styles go on a building one of your businesses uses.", tone: "n")
            }
        } label: {
            VStack(alignment: .leading, spacing: MB.Space.xs) {
                if let art = picture(read, item) { BuildingPicture(art: art, height: 80) }
                Text(item.name).mbFace(12, 700, MB.ink).lineLimit(2).minimumScaleFactor(0.8)
                Text(state.line).mbFace(11, 600, MB.inkSoft).lineLimit(1).minimumScaleFactor(0.7)
            }
            .padding(MB.Space.s)
            .frame(maxWidth: .infinity, minHeight: 64, alignment: .leading)
            .mbCard()
            .overlay(RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous).strokeBorder(MB.brass, lineWidth: architectChosen == item.id ? MB.Stroke.rim : 0))
            .opacity(state == .locked ? 0.6 : 1)
            .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
        .accessibilityIdentifier("style-architect-\(item.id)")
    }

    private func wear(_ read: BuildingFloorsRead, _ item: PremisesLookItem) {
        guard let id = company(read) else { return }
        let itemID: String = item.id
        let put: () -> Void = {
            _ = store.act { (e: inout GameEngine) -> SettingResult in e.usePremisesLook(companyID: id, itemID: itemID, styles: [itemID]) }
            architectChosen = nil
        }
        if SeasonModel.shared.owns(itemID) {
            put()
        } else if let cosmetic = GoldCosmetics.cosmetic(itemID) {
            StorePurchase.ask(.cosmetic(cosmetic), pending: $pending, onShort: { (price: Int) in store.show("You need \(price) gold.", tone: "warn") }, then: { (done: Bool) in
                if done { put() }
            })
        }
    }

    private func use(_ style: CityTuning.Style) {
        sending = true
        Task {
            defer { sending = false }
            do {
                try await CityShared.shared.service.cityStyle(place: placeID, style: style.id)
                let parts: [String] = placeID.split(separator: ".").map(String.init)
                if parts.count > 1 { await CityShared.shared.load(CityKey(countryCode: parts[0], cityID: parts[1])) }
                store.show("\(style.name) it is.", tone: "n")
            } catch {
                store.show(OwnBuildingWords.refusal(error), tone: "warn")
            }
        }
    }
}

enum ArchitectState: Equatable {
    case yours, forGold(Int), locked

    static func of(owned: Bool, gold: Int?) -> ArchitectState {
        if owned { return .yours }
        return gold.map { ArchitectState.forGold($0) } ?? .locked
    }

    var line: String {
        switch self {
        case .yours: return "Yours"
        case .forGold(let price): return "\(price) gold"
        case .locked: return "Locked, from boxes"
        }
    }

    func button(_ name: String) -> String {
        switch self {
        case .yours: return "Use \(name)"
        case .forGold(let price): return "Buy \(name), \(price) gold"
        case .locked: return "Locked"
        }
    }
}
