import Foundation
import GameCore
import Businesses
import Property
import Simulation

struct ArtSlot: Sendable {
    var side: Int = 1
    var near: [BuildingLook] = []
    var room: CityLotRoom? = nil

    func holds(_ art: ArtShape) -> Bool {
        guard let room else { return true }
        let base = CityMapScene.base(CityMapScene.scaled(art))
        return CityLots.fits(width: base.wide, depth: base.deep, in: room)
    }
}

enum CityHomePictures {
    static let houseM2 = 400
    static let houseFloors = 2
    static let sizes: [Int] = [80, 120, 170, 250, 320]

    struct Choice: Equatable, Sendable {
        var country: String
        var level: Int
        var storeys: Int
    }

    static func isHouse(floorM2: Int, floors: Int) -> Bool { floorM2 <= houseM2 && floors <= houseFloors }

    static func choices(country: String) -> [Choice] {
        let low: Set<Int>
        switch BuildingComposer.homeFamily(country) {
        case "nordic": low = [1]
        case "usa", "warm": low = [1, 2]
        default: low = []
        }
        let own: [Choice] = (1...sizes.count).map { Choice(country: country, level: $0, storeys: low.contains($0) ? 1 : 2) }
        return low.isEmpty ? [Choice(country: "NO", level: 1, storeys: 1)] + own : own
    }

    static func ranked(country: String, floorM2: Int, floors: Int, id: String) -> [Choice] {
        let wanted: Int = (sizes.indices.last { floorM2 >= [0, 90, 140, 200, 300][$0] } ?? 0) + 1
        let matching: [Choice] = choices(country: country).filter { $0.storeys == min(max(floors, 1), houseFloors) }
        let close: [Choice] = matching.sorted { (abs($0.level - wanted), $0.level) < (abs($1.level - wanted), $1.level) }
        guard let best = close.first.map({ abs($0.level - wanted) }) else { return [] }
        let alike: [Choice] = close.filter { abs($0.level - wanted) == best || ($0.level < wanted && wanted - $0.level <= 1) }
        let first: Int = CityHash.text(id) % alike.count
        return Array(alike[first...] + alike[..<first]) + close.dropFirst(alike.count)
    }

    static func worn(listed: String?, built: String?, base: String?) -> String? {
        if let listed, !listed.isEmpty, listed != base { return listed }
        return built ?? listed ?? base
    }

    static func turn(style: String?, base: String?, country: String) -> Int {
        let styles: [String] = CityTuning.bundled.styles(country: country).map(\.id)
        guard let style, let at = styles.firstIndex(of: style) else { return 0 }
        let from: Int = base.flatMap { styles.firstIndex(of: $0) } ?? 0
        return (at - from + styles.count) % styles.count
    }

    static func spare(_ picks: [Choice]) -> [Choice] {
        guard picks.first?.storeys == 1 else { return [] }
        let small: [Choice] = [Choice(country: "US", level: 2, storeys: 1), Choice(country: "US", level: 1, storeys: 1), Choice(country: "NO", level: 1, storeys: 1),
                               Choice(country: "ES", level: 2, storeys: 1), Choice(country: "ES", level: 1, storeys: 1)]
        let drawn: Set<String> = Set(picks.map { BuildingComposer.homeFamily($0.country) + "\($0.level)" })
        return small.filter { !drawn.contains(BuildingComposer.homeFamily($0.country) + "\($0.level)") }
    }

    static func turned(_ found: [Choice], by turn: Int) -> [Choice] {
        guard !found.isEmpty else { return [] }
        let picks: [Choice] = turn == 0 ? found : found + spare(found)
        let first: Int = max(turn, 0) % picks.count
        return Array(picks[first...] + picks[..<first])
    }

    static func art(country: String, floorM2: Int, floors: Int, id: String, style: String? = nil, base: String? = nil, slot: ArtSlot, composer: BuildingComposer) -> ArtShape? {
        turned(ranked(country: country, floorM2: floorM2, floors: floors, id: id), by: turn(style: style, base: base, country: country)).lazy
            .compactMap { composer.home(country: $0.country, floorM2: sizes[$0.level - 1], side: slot.side) }
            .first { slot.holds($0) }
    }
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
        if read.place.kind == .house, CityHomePictures.isHouse(floorM2: read.place.floorM2, floors: floors),
           var home = CityHomePictures.art(country: country, floorM2: read.place.floorM2, floors: floors, id: read.id,
                                           style: CityHomePictures.worn(listed: read.holder?.style, built: record.flatMap { engine.buildStyle(of: $0.ref)?.style }, base: read.place.style),
                                           base: read.place.style, slot: slot, composer: composer) {
            home.wear = flips[read.id] ?? 0
            return home
        }
        if read.place.kind == .house {
            let request = BuildingRequest(country: country, style: read.style, floors: floors, floorM2: read.place.floorM2, side: slot.side,
                                          seed: CityHash.text(read.id),
                                          toLet: CityHomePictures.isHouse(floorM2: read.place.floorM2, floors: floors))
            var flats: ArtShape? = holding(request, slot: slot) { composer.building($0, look: composer.look($0, near: slot.near)) }
            flats?.wear = flips[read.id] ?? 0
            return flats
        }
        if read.status != .mine, let look = read.holder?.look, !look.isEmpty, let trade = read.holder?.trade {
            var worn = PremisesLook()
            worn.chosen = look
            let request = BuildingRequest(country: country, style: read.style, floors: floors, floorM2: read.place.floorM2, side: slot.side,
                                          seed: CityHash.text(read.id), tenants: [trade])
            return holding(request, slot: slot) { (asked: BuildingRequest) -> ArtShape? in
                PremisesArt.shape(PremisesArtBase(trade: trade, request: asked), shown: PremisesLookShown(look: worn, week: engine.state.week),
                                  composer: composer, month: GameCalendar.month(week: engine.state.week))
            }
        }
        let chosen: String? = record.flatMap { engine.buildStyle(of: $0.ref)?.style }
        let working: String? = read.place.kind == .warehouse ? "wholesale" : read.place.kind == .farm ? "farm" : nil
        let trade: String? = read.status == .free ? working : read.holder?.trade ?? working
        if working != nil, let trade, let key = composer.set.trades[trade]?.firm, let made = firm(slot: slot, { composer.firm(key, side: $0) }) { return made }
        let request = BuildingRequest(country: country, style: CityHomePictures.worn(listed: read.holder?.style, built: chosen, base: read.place.style) ?? read.style, floors: floors, floorM2: read.place.floorM2, side: slot.side,
                                      seed: CityHash.text(read.id), tenants: trade.map { [$0] } ?? [], toLet: read.status == .free)
        if composer.company(trade: trade, request: request) != nil {
            let made: ArtShape? = firm(slot: slot) { (side: Int) -> ArtShape? in
                var asked = request
                asked.side = side
                return composer.company(trade: trade, request: asked)
            }
            if let made { return made }
        }
        return holding(request, slot: slot) { composer.building($0, look: composer.look($0, near: slot.near)) }
    }

    private static let widestStep = 12
    private static let slimStyle = "glasstower"

    private static func firm(slot: ArtSlot, _ make: (Int) -> ArtShape?) -> ArtShape? {
        guard slot.room != nil else { return make(slot.side) }
        return stride(from: widestStep, through: 1, by: -1).lazy.compactMap(make).first { slot.holds($0) }
    }

    private static func holding(_ request: BuildingRequest, slot: ArtSlot, _ make: (BuildingRequest) -> ArtShape?) -> ArtShape? {
        guard let first = make(request) else { return nil }
        if slot.holds(first) { return first }
        var asked = request
        var smallest: ArtShape = first
        for (side, bays) in [(request.side, 12), (request.side, 9), (1, 9), (1, 6), (1, 4), (1, 1)] {
            asked.side = min(side, request.side)
            asked.floorM2 = min(request.floorM2, bays * 16 * max(request.floors, 1))
            guard let made = make(asked) else { continue }
            if slot.holds(made) { return made }
            smallest = made
        }
        asked.style = slimStyle
        if let slim = make(asked), slot.holds(slim) { return slim }
        return smallest
    }

    static func sign(_ read: CityPlaceRead, engine: GameEngine) -> String? {
        guard read.status != .free, read.holder?.tenure == .lease, let holder = read.holder else { return nil }
        let own: String? = holder.companyKey.flatMap { key in engine.state.companies.first { "own.\($0.id)" == key }?.name }
        return own ?? holder.company
    }
}
