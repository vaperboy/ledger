import SwiftUI
import GameCore
import Countries
import Property
import Simulation

struct CityStreetScreen: View {
    var countryCode: String
    var cityID: String
    @Environment(GameStore.self) private var store
    @State private var read: CityStreetRead?
    @State private var loading = true
    @State private var chosen: String?
    @State private var sending = false

    private var key: CityKey { CityKey(countryCode: countryCode, cityID: cityID) }

    var body: some View {
        let held: CityMapSummary? = store.cityMapSummary(key)
        let streets: [CityStreetCandidate] = held?.read.flatMap { (map: CityMapRead) -> [CityStreetCandidate]? in
            store.engine?.cityStreetCandidates(in: map, leading: (read?.tally ?? []).map(\.street))
        } ?? []
        VStack(spacing: 0) {
            BuildHeader(title: "Street of the month")
            MBScroll(lazy: false) {
                VStack(alignment: .leading, spacing: MB.Space.m) {
                    Text("Which street is best in \(CityStreetMonth.names[Calendar.current.component(.month, from: Date()) - 1])?")
                        .mbFace(24, 800, MB.ink, .title)
                        .fixedSize(horizontal: false, vertical: true)
                    RealTimeLabel("The vote is for the real month, \(CityStreetMonth.names[Calendar.current.component(.month, from: Date()) - 1]).")
                    BuildNote(text: "The winner gets a plaque on the street.")
                    if loading {
                        BuildNote(text: "Fetching the votes.")
                    } else if read == nil {
                        MBEmptyState.error(title: "Voting opens when the city is online.", retry: { Task { read = await store.loadCityStreet(key); chosen = read?.mine } })
                    } else if streets.isEmpty {
                        BuildNote(text: "No street to vote for yet.")
                    }
                    ForEach(streets) { (street: CityStreetCandidate) in card(street, map: held?.read) }
                    if let read, !streets.isEmpty { action(read) }
                }
                .padding(.horizontal, MB.Space.page)
                .padding(.bottom, MB.Space.page)
            }
        }
        .buildPage()
        .accessibilityIdentifier("city-street-page")
        .task {
            await CityShared.shared.load(key)
            read = await store.loadCityStreet(key)
            chosen = read?.mine
            loading = false
        }
    }

    private func card(_ street: CityStreetCandidate, map: CityMapRead?) -> some View {
        let picked: Bool = chosen == street.street
        let art: ArtShape? = map?.place(street.placeID).flatMap { (place: CityPlaceRead) -> ArtShape? in
            store.engine.flatMap { CitySceneKeep.art(place, engine: $0) }
        }
        let shape = RoundedRectangle(cornerRadius: MB.Space.l, style: .continuous)
        return Button {
            MBHaptics.play(.tick)
            chosen = street.street
        } label: {
            VStack(alignment: .leading, spacing: MB.Space.xs) {
                if let art { BuildingPicture(art: art, height: 110).frame(maxWidth: .infinity) }
                HStack(alignment: .bottom, spacing: MB.Space.s) {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(street.street).mbFace(17, 800, MB.ink, .title).lineLimit(1).minimumScaleFactor(0.7)
                        Text(street.line).mbFace(12, 500, MB.inkSoft).lineLimit(2)
                    }
                    Spacer(minLength: MB.Space.s)
                    ZStack {
                        Circle().strokeBorder(MBInk(picked ? MB.brass : MB.ink), lineWidth: 2)
                        if picked {
                            Circle().fill(MBInk(MB.brass))
                            MBIconView(.check, size: MB.Icon.s, color: MB.brassInk)
                        }
                    }
                    .frame(width: 26, height: 26)
                }
            }
            .padding(MB.Space.m)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(shape.fill(MBInk(MB.well)))
            .overlay(shape.strokeBorder(picked ? MB.brass : MB.inkSoft.opacity(0.3), lineWidth: picked ? 2 : 1))
            .contentShape(shape)
        }
        .buttonStyle(MBPressStyle())
        .accessibilityAddTraits(picked ? .isSelected : [])
        .accessibilityIdentifier("city-street-\(street.street)")
    }

    @ViewBuilder private func action(_ found: CityStreetRead) -> some View {
        if !found.canVote {
            BuildNote(text: "Take a place in this city to vote.")
        } else {
            Button(chosen.map { "Vote for \($0)" } ?? "Pick a street") { vote() }
                .buttonStyle(BuildButtonStyle())
                .disabled(sending || chosen == nil || chosen == found.mine)
                .accessibilityIdentifier("city-street-send")
            if let mine = found.mine { BuildNote(text: "Your vote is for \(mine). You can change it until the month ends.") }
        }
    }

    private func vote() {
        guard let chosen, !sending else { return }
        sending = true
        Task { @MainActor in
            defer { sending = false }
            if let answer = await store.loadCityStreet(key, voting: chosen) {
                read = answer
                MBHaptics.play(.outcomeGood)
            } else {
                store.show("The vote did not go through. Try again.", tone: "warn")
            }
        }
    }
}

struct CityMeasuresScreen: View {
    var placeID: String
    @Environment(GameStore.self) private var store
    @State private var before: AreaBuildingStatus?

    private static let groups: [(title: String, measures: [AreaMeasure])] = [
        ("Fewer break-ins", [.alarm, .locks, .cameras]),
        ("Much less flood damage", [.floodBarrier]),
        ("Less noise and smoke", [.filters, .solarRoof])
    ]

    var body: some View {
        let ref: AssetRef? = store.engine?.areaRef(placeID: placeID)
        let status: AreaBuildingStatus? = ref.flatMap { store.engine?.areaStatus($0) }
        MBScroll(lazy: false) {
            VStack(alignment: .leading, spacing: MB.Space.m) {
                hero(ref.flatMap { store.engine?.cityPlace(of: $0)?.address } ?? "")
                if let ref, let status {
                    owned(ref, status: status)
                } else {
                    PlaceHeadline(title: "This place is not yours.", sentence: "You can protect the places you own.")
                    Button("See my places") { store.selectTab(.build, resetRoot: true) }
                        .buttonStyle(BuildButtonStyle())
                        .accessibilityIdentifier("city-measures-places")
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .buildPage()
        .mbDayNightLook()
        .accessibilityIdentifier("city-measures-page")
    }

    private func hero(_ address: String) -> some View {
        PlaceHero(title: "Protect the place", subtitle: address) {
            PlaceArtLayer(key: .city(placeID)) {
                MBIconView(.building, size: MB.Icon.l, color: MB.inkSoft).frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }

    @ViewBuilder private func owned(_ ref: AssetRef, status: AreaBuildingStatus) -> some View {
        let cash: Double = store.engine?.state.cash ?? 0
        PlaceHeadline(title: headline(status), sentence: "You have \(store.buildMoney(cash)) \(before == nil ? "in cash" : "left").")
        PlaceFacts(facts: facts(status))
            .padding(.vertical, MB.Space.s)
            .overlay(alignment: .top) { MBHairline() }
        ForEach(Self.groups.indices, id: \.self) { (index: Int) in
            let group: (title: String, measures: [AreaMeasure]) = Self.groups[index]
            VStack(alignment: .leading, spacing: 0) {
                Text(group.title).mbFace(15, 700, MB.gain).accessibilityAddTraits(.isHeader)
                let options: [AreaBuildingStatus.Measure] = status.measures.filter { group.measures.contains($0.measure) }
                ForEach(options) { (option: AreaBuildingStatus.Measure) in
                    if option.id != options.first?.id { MBHairline() }
                    measure(option, ref: ref, cash: cash)
                }
            }
        }
    }

    private func headline(_ status: AreaBuildingStatus) -> String {
        if let before, status.premiumPercent < before.premiumPercent { return "Insurance just got cheaper." }
        if status.premiumPercent > 100 { return "Insurance costs more here." }
        return status.premiumPercent < 100 ? "Insurance costs less here." : "Insurance costs the usual price here."
    }

    private func facts(_ status: AreaBuildingStatus) -> [PlaceFact] {
        let premium: String = CityAreaText.percent(status.premiumPercent)
        let oldPremium: String? = before.flatMap { $0.premiumPercent == status.premiumPercent ? nil : CityAreaText.percent($0.premiumPercent) }
        let oldBreakIn: Int? = before.flatMap { $0.risk.breakIn == status.risk.breakIn ? nil : $0.risk.breakIn }
        let oldFlood: Int? = before.flatMap { $0.risk.flood == status.risk.flood ? nil : $0.risk.flood }
        return [
            PlaceFact(value: premium, label: "of the usual price", note: oldPremium.map { "was \($0)" } ?? ""),
            PlaceFact(value: "\(status.risk.breakIn) of 100", label: "break-in risk", note: oldBreakIn.map { "was \($0)" } ?? ""),
            PlaceFact(value: "\(status.risk.flood) of 100", label: "flood risk", note: oldFlood.map { "was \($0)" } ?? "")
        ]
    }

    private func measure(_ option: AreaBuildingStatus.Measure, ref: AssetRef, cash: Double) -> some View {
        let title: String = Self.title(option.measure)
        let short: Bool = !option.fitted && cash < option.cost
        return HStack(spacing: MB.Space.m) {
            MBIconView(Self.icon(option.measure), size: MB.Icon.m, color: MB.gain)
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                Text(title).mbFace(16, 700, MB.ink)
                if !option.fitted {
                    Text(store.buildMoney(option.cost) + Self.extra(option.measure)).mbFace(13, 500, MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                }
                if short { Text("Not enough cash for this.").mbFace(13, 500, MB.loss).fixedSize(horizontal: false, vertical: true) }
            }
            Spacer(minLength: MB.Space.s)
            if option.fitted {
                HStack(spacing: MB.Space.xs) {
                    MBIconView(.check, size: MB.Icon.s, color: MB.gain)
                    Text("Fitted").mbFace(14, 700, MB.gain)
                }
            } else {
                Button("Fit") { fit(option.measure, on: ref) }
                    .buttonStyle(BuildButtonStyle())
                    .fixedSize()
                    .disabled(short)
                    .accessibilityLabel("Fit \(title.lowercased())")
                    .accessibilityIdentifier("city-measure-\(option.measure.rawValue)")
            }
        }
        .padding(.vertical, MB.Space.s)
        .frame(minHeight: MB.Space.touch)
    }

    private func fit(_ measure: AreaMeasure, on ref: AssetRef) {
        let held: AreaBuildingStatus? = store.engine?.areaStatus(ref)
        if store.act({ (e: inout GameEngine) in e.fitAreaMeasure(measure, on: ref) }) != true {
            store.show("Not enough cash for this.", tone: "warn")
        } else if before == nil {
            before = held
        }
    }

    static func title(_ measure: AreaMeasure) -> String {
        switch measure {
        case .alarm: return "Alarm"
        case .locks: return "Locks"
        case .cameras: return "Cameras"
        case .floodBarrier: return "Flood barrier"
        case .filters: return "Filter"
        case .solarRoof: return "Solar roof"
        }
    }

    private static func extra(_ measure: AreaMeasure) -> String {
        switch measure {
        case .filters: return ", kinder to the neighbours"
        case .solarRoof: return ", less smoke only"
        default: return ""
        }
    }

    private static func icon(_ measure: AreaMeasure) -> MBIcon {
        switch measure {
        case .alarm: return .bell
        case .locks: return .lock
        case .cameras: return .eye
        case .floodBarrier: return .rain
        case .filters: return .filter
        case .solarRoof: return .sun
        }
    }
}
