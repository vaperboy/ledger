import SwiftUI
import GameCore
import Countries
import Property
import Simulation

struct CityNeighbourActions: View {
    var town: CityKey
    var place: CityPlaceRead
    @Environment(GameStore.self) private var store
    @Environment(OnlineSession.self) private var online: OnlineSession?
    @State private var problem: String?
    @State private var asking = false

    private var shared: CityNeighbours { CityNeighbours.shared }

    var body: some View {
        VStack(spacing: MB.Space.s) {
            if place.status == .mine {
                if canChange { open("Change use", .useChange(town, placeID: place.id), "city-use-open") }
                if LaterFeatures.offers(.placeContests) && myTrade != nil && !shared.contests.isEmpty { open("Contests", .contest(id: nil), "city-contests-open") }
            } else if LaterFeatures.offers(.placeContests), let mine = rivalPlace {
                Button("Ask for a contest") { ask(mine) }
                    .buttonStyle(BuildButtonStyle(kind: .outline))
                    .disabled(asking)
                    .accessibilityIdentifier("city-contest-ask")
            }
            if shared.party(town, placeID: place.id) != nil { open("Opening party", .party(town, placeID: place.id), "city-party-open") }
            if shared.rare[town]?.contains(where: { $0.placeID == place.id && !$0.taken }) == true {
                open("Sealed bids", .sealed(town, placeID: place.id), "city-sealed-open")
            }
            if let problem { BuildNote(text: problem) }
        }
        .task(id: place.id) {
            guard let online, online.isSignedIn else { return }
            await shared.load(town, service: online.service)
        }
    }

    private var canChange: Bool {
        guard let record = store.engine?.state.cityRecord(placeID: place.id), record.ref.kind == .building else { return false }
        return place.holder?.tenure != .lease
    }

    private var myTrade: String? {
        store.engine?.state.cityRecord(placeID: place.id)?.usedBy.flatMap { store.engine?.state.company($0)?.type }
    }

    private var rivalPlace: String? {
        guard place.status == .taken, let trade = place.holder?.trade, let engine = store.engine else { return nil }
        return engine.state.companies.filter { $0.status.isLive && $0.type == trade && $0.cityID == town.cityID }
            .compactMap { engine.cityPlaceID(ofCompany: $0.id) }.first
    }

    private func open(_ title: String, _ page: CityLifePage, _ id: String) -> some View {
        Button(title) { store.push(.cityLife(page)) }
            .buttonStyle(BuildButtonStyle(kind: .outline))
            .accessibilityIdentifier(id)
    }

    private func ask(_ mine: String) {
        guard let online else { return }
        asking = true
        Task {
            do {
                let made = try await online.service.cityContestAsk(mine: mine, theirs: place.id)
                _ = await shared.loadContests(service: online.service)
                problem = nil
                store.push(.cityLife(.contest(id: made.id)))
            } catch {
                problem = CityNeighbourWords.refusal(error)
            }
            asking = false
        }
    }
}

struct CityNeighbourLinks: View {
    var town: CityKey
    @Environment(GameStore.self) private var store

    var body: some View {
        VStack(spacing: MB.Space.s) {
            if LaterFeatures.offers(.placeContests) { link("Contests", .contest(id: nil), "city-records-contests") }
            link("Rare places, sealed bids", .sealed(town, placeID: nil), "city-records-sealed")
        }
        .padding(.top, MB.Space.s)
    }

    private func link(_ title: String, _ page: CityLifePage, _ id: String) -> some View {
        Button(title) { store.push(.cityLife(page)) }
            .buttonStyle(BuildButtonStyle(kind: .outline))
            .accessibilityIdentifier(id)
    }
}
