import SwiftUI
import Observation
import GameCore
import Production
import LateGame
import Countries
import Simulation

struct CityLandmarkMark: Equatable, Sendable {
    var kind: String
    var opened: Bool
    var done: Int
    var stages: Int

    var word: String { kind.prefix(1).uppercased() + kind.dropFirst() }

    var label: String { opened ? word : "\(word) \(done) of \(stages)" }
}

enum CityLandmarkDressing {
    static func art(_ mark: CityLandmarkMark, composer: BuildingComposer) -> ArtShape? {
        switch mark.kind {
        case "stadium": return mark.opened ? composer.firm("stadium", side: 4) : composer.firm("stadium", side: 1)
        case "airport": return mark.opened ? composer.firm("hangar", side: 4) : composer.firm("hangar", side: 1)
        case "bridge": return composer.sprite(composer.set.nature["bridge.road"], name: "bridge.road", scale: mark.opened ? 0.3 : 0.2)
        default: return nil
        }
    }

    static func dressed(_ site: CityMapSite, _ marks: [CityLandmarkMark], composer: BuildingComposer?) -> CityMapSite {
        guard let composer, let mark = marks.first(where: { site.name.hasPrefix($0.word) }) else { return site }
        var next: CityMapSite = site
        next.name = mark.label
        next.art = art(mark, composer: composer)
        next.opened = mark.opened
        return next
    }
}

enum LandmarkWords {
    static let kinds: [String] = ["stadium", "bridge", "airport"]

    static func title(_ kind: String) -> String {
        switch kind {
        case "stadium": return "Stadium"
        case "bridge": return "Bridge"
        case "airport": return "Airport"
        default: return kind
        }
    }

    static func gives(_ kind: String) -> String {
        switch kind {
        case "stadium": return "More customers for every business in the city, from 3 real days before a hosted event to 3 real days after it."
        case "bridge": return "Shorter deliveries across the river, and more customers near the crossing."
        case "airport": return "Brings visitors: more customers for every business in the city."
        default: return ""
        }
    }

    static func checks(_ kind: String) -> [String] {
        guard kind == "stadium" else { return [gives(kind)] }
        let effect: String = LateTuning.bundled.landmarks.kinds[kind].map { Figures.percent($0.effect, decimals: 0) } ?? ""
        return ["\(effect) more customers every day you play on an event day", "Big events with more than \(LateTuning.bundled.events.stadiumAboveStands) stands"]
    }

    static let upkeepRealDays = 4
    static let importRealDays = 2
    static var upkeepEvery: String { "Upkeep every \(upkeepRealDays) real days" }

    static func buildTime(_ kind: String) -> String { RoadText.realDays(stages(kind)) }

    static func opensIn(_ stagesLeft: Int) -> String { "Stage by stage. Opens in about \(RoadText.realDays(max(1, stagesLeft)))." }

    static func price(_ kind: String) -> Double {
        LandmarkKindID(rawValue: kind).map { Double(LandmarkRules.price($0)) } ?? 0
    }

    static func stages(_ kind: String) -> Int {
        LandmarkKindID(rawValue: kind).map { LandmarkRules.stages($0) } ?? 0
    }

    private static let goods: ProductionCatalogue? = try? ProductionCatalogue.bundled()

    static func good(_ id: String) -> String { goods?.good(GoodID(rawValue: id))?.name ?? id.capitalized }

    static func unit(_ id: String) -> (one: String, many: String) {
        switch goods?.good(GoodID(rawValue: id))?.unit {
        case .tonne?: return ("tonne", "tonnes")
        case .kilogram?: return ("kg", "kg")
        case .cubicMetre?: return ("m\u{00B3}", "m\u{00B3}")
        default: return ("unit", "units")
        }
    }
}

@MainActor @Observable
final class LandmarkShelf {
    static let shared = LandmarkShelf()

    private(set) var rows: [String: [LandmarkRow]] = [:]
    private(set) var funding: [String: [LandmarkFundingRow]] = [:]
    private(set) var events: [String: [CityEventRow]] = [:]
    private(set) var failed: [String: String] = [:]
    var tapped: String?
    static var fundingPage: ((CityKey, String) -> AnyView)?

    func marks(_ key: CityKey) -> [CityLandmarkMark] {
        (rows[key.text] ?? []).map { CityLandmarkMark(kind: $0.kind, opened: $0.status == "open", done: $0.stagesDone, stages: $0.stages) }
    }

    func stamp(_ key: CityKey) -> String {
        marks(key).map { "\($0.kind)\($0.opened ? 1 : 0)\($0.done)" }.joined()
    }

    func loaded(_ key: CityKey) -> Bool { rows[key.text] != nil }

    func load(_ key: CityKey, store: GameStore, online: OnlineSession) async {
        guard online.isSignedIn else {
            failed[key.text] = OnlineError.notSignedIn.errorDescription
            return
        }
        do {
            let found: [LandmarkRow] = try await online.service.landmarks(country: key.countryCode, city: key.cityID)
            let asked: [LandmarkFundingRow] = (try? await online.service.landmarkFunding(country: key.countryCode, city: key.cityID)) ?? []
            let held: [CityEventRow] = (try? await online.service.cityEvents(country: key.countryCode, city: key.cityID)) ?? []
            rows[key.text] = found
            funding[key.text] = asked
            events[key.text] = held
            failed[key.text] = nil
            let open: [CityLandmarkOpen] = found.filter { $0.status == "open" }.map { CityLandmarkOpen(kind: $0.kind, upkeepPaid: $0.upkeepPaid) }
            let busy: Bool = held.contains { abs(EventDays.ahead($0.day)) <= 3 }
            let days: [Int] = held.compactMap { SeasonCatalog.eraDay($0.day) }
            store.whenIdle { store.act { (e: inout GameEngine) in e.noteCityLandmarks(key.text, open: open, eventThisWeek: busy, events: days) } }
        } catch {
            failed[key.text] = (error as? OnlineError)?.errorDescription ?? "Not available right now."
        }
    }
}
