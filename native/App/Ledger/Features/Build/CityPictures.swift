import Foundation
import GameCore
import Businesses
import Property
import Simulation

struct ArtSlot: Sendable {
    var side: Int = 1
    var near: [BuildingLook] = []
}

enum CityMapPictures {
    static func art(_ read: CityPlaceRead, slot: ArtSlot, engine: GameEngine, composer: BuildingComposer? = .bundled, flips: [String: Double] = [:]) -> ArtShape? {
        let country: String = String(read.id.split(separator: ".").first ?? "")
        let record = read.status == .mine ? engine.state.cityRecord(placeID: read.id) : nil
        var floors: Int = max(read.place.floors, 1)
        if let ref = record?.ref {
            if ref.kind == .plot {
                let index = BuildingArtIndex.bundled
                return engine.buildProjectProgress(onPlot: ref).flatMap { index.site(progress: $0) }.map { index.shape($0, side: slot.side) }
            }
            if let built = engine.buildBuilding(ref.id) { floors = built.floors }
            if let looked = PlaceLooks.art(engine, ref: ref, country: country, side: slot.side) { return looked }
        }
        guard let composer, read.place.floorM2 > 0 || record != nil else { return nil }
        if read.place.kind == .house {
            var home: ArtShape? = composer.home(country: country, floorM2: read.place.floorM2, side: slot.side, floors: floors)
            home?.wear = flips[read.id] ?? 0
            return home
        }
        if read.status != .mine, let look = read.holder?.look, !look.isEmpty, let trade = read.holder?.trade {
            var worn = PremisesLook()
            worn.chosen = look
            let request = BuildingRequest(country: country, style: read.style, floors: floors, floorM2: read.place.floorM2, side: slot.side,
                                          seed: CityHash.text(read.id), tenants: [trade])
            return PremisesArt.shape(PremisesArtBase(trade: trade, request: request), shown: PremisesLookShown(look: worn, week: engine.state.week),
                                     composer: composer, month: GameCalendar.month(week: engine.state.week))
        }
        let chosen: String? = record.flatMap { engine.buildStyle(of: $0.ref)?.style }
        let working: String? = read.place.kind == .warehouse ? "wholesale" : read.place.kind == .farm ? "farm" : nil
        let trade: String? = read.status == .free ? working : read.holder?.trade ?? working
        if working != nil, let trade, let key = composer.set.trades[trade]?.firm, let made = composer.firm(key, side: slot.side) { return made }
        let request = BuildingRequest(country: country, style: chosen ?? read.style, floors: floors, floorM2: read.place.floorM2, side: slot.side,
                                      seed: CityHash.text(read.id), tenants: trade.map { [$0] } ?? [], toLet: read.status == .free)
        if let made = composer.company(trade: trade, request: request) { return made }
        return composer.building(request, look: composer.look(request, near: slot.near))
    }

    static func sign(_ read: CityPlaceRead, engine: GameEngine) -> String? {
        guard read.status != .free, read.holder?.tenure == .lease, let holder = read.holder else { return nil }
        let own: String? = holder.companyKey.flatMap { key in engine.state.companies.first { "own.\($0.id)" == key }?.name }
        return own ?? holder.company
    }
}
