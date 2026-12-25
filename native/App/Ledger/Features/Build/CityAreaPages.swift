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
            store.engine.flatMap { CityMapPictures.art(place, slot: ArtSlot(), engine: $0) }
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

    var body: some View {
        let ref: AssetRef? = store.engine?.areaRef(placeID: placeID)
        let status: AreaBuildingStatus? = ref.flatMap { store.engine?.areaStatus($0) }
        VStack(spacing: 0) {
            BuildHeader(title: "Protect the place")
            MBScroll(lazy: false) {
                VStack(alignment: .leading, spacing: MB.Space.s) {
                    if let ref, let status {
                        BuildNote(text: "Insurance here is \(CityAreaText.percent(status.premiumPercent)) of the usual price. Break-in risk \(status.risk.breakIn) of 100, flood risk \(status.risk.flood) of 100.")
                        ForEach(status.measures) { (option: AreaBuildingStatus.Measure) in measure(option, ref: ref) }
                    } else {
                        BuildNote(text: "This place is not yours.")
                    }
                }
                .padding(.horizontal, MB.Space.page)
                .padding(.bottom, MB.Space.page)
            }
        }
        .buildPage()
        .accessibilityIdentifier("city-measures-page")
    }

    @ViewBuilder private func measure(_ option: AreaBuildingStatus.Measure, ref: AssetRef) -> some View {
        let words = Self.words(option.measure)
        CityAreaRow(icon: option.fitted ? .check : .shield, tint: option.fitted ? MB.gain : MB.ink, title: words.title, detail: words.detail,
                    value: option.fitted ? "Fitted" : store.engine?.homeCurrency.amount(option.cost) ?? "")
        if !option.fitted {
            Button("Fit \(words.title.lowercased())") {
                if store.act({ (e: inout GameEngine) in e.fitAreaMeasure(option.measure, on: ref) }) != true {
                    store.show("Not enough cash for this.", tone: "warn")
                }
            }
            .buttonStyle(BuildButtonStyle(kind: .outline))
            .accessibilityIdentifier("city-measure-\(option.measure.rawValue)")
        }
    }

    static func words(_ measure: AreaMeasure) -> (title: String, detail: String) {
        switch measure {
        case .alarm: return ("Alarm", "Fewer break-ins")
        case .locks: return ("Locks", "Fewer break-ins")
        case .cameras: return ("Cameras", "Fewer break-ins")
        case .floodBarrier: return ("Flood barrier", "Much less flood damage")
        case .filters: return ("Filter", "Less noise and smoke for the neighbours")
        case .solarRoof: return ("Solar roof", "Less smoke from power use")
        }
    }
}
