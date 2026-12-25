import SwiftUI
import Observation
import GameCore
import Countries
import Property
import Simulation

enum CityLifePage: Hashable {
    case contest(id: String?)
    case party(CityKey, placeID: String)
    case useChange(CityKey, placeID: String)
    case sealed(CityKey, placeID: String?)
    case closingSale

    var key: String {
        switch self {
        case .contest(let id): return "city.contest.\(id ?? "all")"
        case .party(_, let place): return "city.party.\(place)"
        case .useChange(_, let place): return "city.use.\(place)"
        case .sealed(let town, _): return "city.sealed.\(town.text)"
        case .closingSale: return "city.closingSale"
        }
    }
}

struct CityLifeScreen: View {
    var page: CityLifePage

    var body: some View {
        switch page {
        case .contest(let id): CityContestScreen(contestID: id)
        case .party(let town, let placeID): CityPartyScreen(town: town, placeID: placeID)
        case .useChange(let town, let placeID): CityUseChangeScreen(town: town, placeID: placeID)
        case .sealed(let town, let placeID): CitySealedScreen(town: town, placeID: placeID)
        case .closingSale: ClosingSaleScreen()
        }
    }
}

@MainActor @Observable final class CityNeighbours {
    private(set) var contestsReadAt: Date?
    static let shared = CityNeighbours()

    private(set) var changes: [CityKey: [CityChange]] = [:]
    private(set) var parties: [CityKey: CityPartyRead] = [:]
    private(set) var rare: [CityKey: [CityRarePlace]] = [:]
    private(set) var contests: [CityRivalry] = []
    private var asked: Set<CityKey> = []
    var closedParties: Set<String> = []
    private(set) var awayClosed: Set<CityKey> = []

    func away(_ town: CityKey) -> [CityChange] { awayClosed.contains(town) ? [] : news(town) }

    func news(_ town: CityKey) -> [CityChange] {
        let pick: ([CityChange], Int) -> [CityChange] = CityChange.short
        return pick(changes[town] ?? [], 5)
    }

    func dismissAway(_ town: CityKey) { awayClosed.insert(town) }

    static func once(_ changes: [CityChange], openings: [CityOpeningNear]) -> [CityChange] {
        let partied = Set(openings.map(\.placeID))
        return changes.filter { $0.kind != .opened || !partied.contains($0.placeID) }
    }

    func listed(_ town: CityKey) -> [CityChange] { CityNeighbours.once(news(town), openings: parties[town]?.near ?? []) }

    func newsCount(_ town: CityKey) -> Int {
        listed(town).count + (parties[town]?.near.filter { !$0.visited && $0.gift == nil }.count ?? 0) + contests.count
    }

    func openParty(_ town: CityKey) -> CityOpeningNear? {
        parties[town]?.near.first { !$0.visited && $0.gift == nil && !closedParties.contains($0.placeID) }
    }

    func party(_ town: CityKey, placeID: String) -> CityOpeningNear? { parties[town]?.near.first { $0.placeID == placeID } }

    func load(_ town: CityKey, service: any OnlineService) async {
        if !asked.contains(town), let read = try? await service.cityChanges(country: town.countryCode, city: town.cityID, mark: true) {
            asked.insert(town)
            if !read.changes.isEmpty { changes[town] = read.changes }
        }
        await loadParties(town, service: service)
        if let found = try? await service.citySpecials(country: town.countryCode, city: town.cityID) { rare[town] = found.rare }
        await loadContests(service: service)
    }

    func loadParties(_ town: CityKey, service: any CityNeighbourService) async {
        if let read = try? await service.cityParties(country: town.countryCode, city: town.cityID) { parties[town] = read }
    }

    @discardableResult
    func loadContests(service: any CityNeighbourService) async -> Bool {
        guard let list = try? await service.cityContests() else { return false }
        contests = list
        contestsReadAt = Date()
        return true
    }
}

enum CityNeighbourWords {
    static func refusal(_ error: Error) -> String {
        guard case OnlineError.rejected(let why) = error else { return error.localizedDescription }
        let words: [(String, String)] = [
            ("already_sent", "You have already sent a gift."), ("own_listing", "This is your own opening."), ("no_party", "The party is over."),
            ("not_same_trade", "A contest needs two businesses of the same kind in one town."), ("rivalry_busy", "One of the two is already in a contest."),
            ("closed", "This has closed."), ("already_bid", "You have already bid."), ("in_grace", GraceWords.blocked),
            ("not_a_bargain", "The price is too high for a closing sale."), ("company_open", "The business is still open."),
            ("still_building", "The work is not finished yet."), ("in_use", "Someone is using it. Empty it first."), ("not_sealed", "You need a place in this town before you can bid.")
        ]
        return words.first { why.contains($0.0) }?.1 ?? CityWords.refusal(error)
    }

    static func when(_ epoch: Double) -> String { RealTimeWords.when(Date(timeIntervalSince1970: epoch)) }

    static func daysLeft(_ epoch: Double, now: Date = Date()) -> Int { max(0, Int(((epoch - now.timeIntervalSince1970) / 86_400).rounded(.up))) }

    static func trade(_ id: String?, engine: GameEngine?) -> String {
        id.flatMap { engine?.data.catalog[$0]?.name.lowercased() } ?? "shop"
    }

    static func changeTitle(_ change: CityChange, engine: GameEngine?) -> (String, String) {
        let name: String = change.company ?? "A business"
        let near: String = change.distance == 0 ? "on your block" : "near you"
        switch change.kind {
        case .opened:
            let by: String = change.owner.map { "\(name), by \($0)" } ?? "\(name), \(change.address)"
            return ("A \(trade(change.trade, engine: engine)) opened \(near)", by)
        case .closed: return (change.company.map { "\($0) closed" } ?? "A shop closed", "\(change.address) is empty")
        case .taken: return ("A new neighbour", "\(change.owner ?? "Someone") took \(change.address)")
        case .sold: return ("A place was sold", change.address)
        case .forSale: return ("A place is for sale \(near)", change.address)
        case .freed: return ("A place is free near you", change.address)
        case .building: return ("Building work \(near)", change.address)
        case .popup: return ("A pop-up \(near)", change.address)
        case .centre: return ("A shopping centre \(near)", change.address)
        case .restoring: return ("Restoring has started", change.address)
        case .restored: return ("A landmark is restored", change.address)
        }
    }
}

struct CityPlacePicture: View {
    var read: CityPlaceRead?
    var height: CGFloat = 40
    @Environment(GameStore.self) private var store

    var body: some View {
        if let read, let engine = store.engine, let art = CitySceneKeep.art(read, engine: engine) {
            BuildingPicture(art: art, height: height)
        } else {
            MBIconView(.storefront, size: MB.Icon.l, color: MB.inkSoft)
                .frame(maxWidth: .infinity)
                .frame(height: height)
        }
    }
}

struct CityNeighbourFacts: View {
    var icon: MBIcon
    var title: String
    var detail: String

    var body: some View {
        HStack(spacing: MB.Space.s) {
            MBIconView(icon, size: MB.Icon.m, color: MB.brass)
                .frame(width: MB.Space.touch)
            VStack(alignment: .leading, spacing: 0) {
                Text(title).mbFace(14, 800, MB.ink)
                Text(detail).mbFace(12, 500, MB.inkSoft)
            }
            Spacer(minLength: 0)
        }
        .frame(minHeight: MB.Space.touch)
        .accessibilityElement(children: .combine)
    }
}

extension CityRarePlace {
    var title: String {
        switch kind {
        case .cinema: return "The old cinema"
        case .corner: return "Corner on the main square"
        case .lighthouse: return "The lighthouse"
        }
    }

    var short: String {
        switch kind {
        case .cinema: return "Old cinema"
        case .corner: return "Square corner"
        case .lighthouse: return "Lighthouse"
        }
    }
}
