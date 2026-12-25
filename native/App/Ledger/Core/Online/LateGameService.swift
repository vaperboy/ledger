import Foundation
import OnlineLogic
import GameCore
import Simulation

struct LandmarkMaterial: Decodable, Equatable, Sendable {
    var good: String
    var price: Double?
}

struct LandmarkFunder: Decodable, Equatable, Sendable {
    var name: String?
    var amount: Double
    var mine: Bool
    var state: Bool
}

struct LandmarkRow: Decodable, Equatable, Identifiable, Sendable {
    var id: String
    var kind: String
    var status: String
    var stagesDone: Int
    var stages: Int
    var materialNeeded: Double?
    var materialSupplied: Double?
    var maySupply: Bool
    var materials: [LandmarkMaterial]
    var upkeep: Double
    var upkeepPaid: Bool
    var paidUntil: Double?
    var openedAt: String?
    var funders: [LandmarkFunder]
    var suppliers: [String]
}

struct LandmarkFundingRow: Decodable, Equatable, Sendable {
    var id: String?
    var kind: String
    var label: String
    var target: Double
    var raised: Double
    var status: String
    var expiresAt: Double?
    var stateShare: Double?
}

struct EventStandRow: Decodable, Equatable, Identifiable, Sendable {
    var owner: String
    var name: String
    var mine: Bool
    var visitors: Int

    var id: String { owner }
}

struct CityEventRow: Decodable, Equatable, Identifiable, Sendable {
    var id: String
    var kind: String
    var colour: Int
    var place: String
    var day: String
    var host: String
    var mine: Bool
    var stands: Int
    var fee: Double
    var openToAll: Bool
    var taken: [EventStandRow]
    var youAreNew: Bool?
    var yourFee: Double?
}

struct NewPlayerStateRead: Decodable, Equatable, Sendable {
    var isNew: Bool
    var realDaysLeft: Int
}

struct HelpfulRow: Decodable, Equatable, Identifiable, Sendable {
    var player: String
    var name: String
    var points: Int
    var helped: Int
    var place: Int
    var mine: Bool
    var moved: Int? = nil

    var id: String { player }
}

struct HelpfulRead: Decodable, Equatable, Sendable {
    struct Mine: Decodable, Equatable, Sendable {
        var points: Int
        var helped: Int
        var place: Int
        var moved: Int? = nil
    }

    var rows: [HelpfulRow]
    var mine: Mine?
}

struct SponsorshipRow: Decodable, Equatable, Identifiable, Sendable {
    var id: String
    var sponsor: String?
    var company: String
    var amount: Double
}

struct SponsorshipsRead: Decodable, Equatable, Sendable {
    var given: [SponsorshipRow]
    var received: [SponsorshipRow]
}

struct MuseumListing: Decodable, Equatable, Identifiable, Sendable {
    var owner: String
    var name: String?
    var key: String
    var visit: HomeVisit
    var mine: Bool
    var visits: Int
    var loans: [MuseumLoan]? = nil
    var likes: Int? = nil
    var liked: Bool? = nil

    var id: String { owner + "." + key }
}

struct MuseumLoan: Decodable, Equatable, Identifiable, Sendable {
    var id: String
    var title: String
    var kind: String
    var artItemID: String
    var name: String?
    var until: String
}

struct MuseumLendTarget: Decodable, Equatable, Identifiable, Sendable {
    var owner: String
    var name: String?
    var room: Int

    var id: String { owner }
}

struct MuseumGivenLoan: Decodable, Equatable, Sendable {
    var thingID: String
    var title: String
    var name: String?
    var until: String
}

struct MuseumLoansRead: Decodable, Equatable, Sendable {
    var given: [MuseumGivenLoan]
    var received: [MuseumLoan]
}

struct MuseumLendAnswer: Decodable, Equatable, Sendable {
    var until: String
}

struct SponsorCompanyCard: Decodable, Equatable, Sendable {
    var day: Int
}

struct SponsorRoomRead: Decodable, Equatable, Sendable {
    var limit: Double
    var received: Double
    var isNew: Bool
    var pairLeft: Double
    var points: Int
    var sponsors: [String]
}

struct MuseumVisitors: Decodable, Equatable, Sendable {
    struct Person: Decodable, Equatable, Sendable {
        var name: String?
        var day: String
    }

    var count: Int
    var people: [Person]
}

protocol LateGameService: Sendable {
    func newPlayerState() async throws -> NewPlayerStateRead
    func sponsorRoom(owner: String) async throws -> SponsorRoomRead
    func museumVisitors() async throws -> MuseumVisitors
    func landmarks(country: String, city: String) async throws -> [LandmarkRow]
    func landmarkFunding(country: String, city: String) async throws -> [LandmarkFundingRow]
    func cityEvents(country: String, city: String) async throws -> [CityEventRow]
    func visitStand(event: String, owner: String) async throws
    func helpfulRanking() async throws -> HelpfulRead
    func sponsorships() async throws -> SponsorshipsRead
    func museums(country: String?) async throws -> [MuseumListing]
    func visitMuseum(owner: String) async throws -> MuseumListing
    func museumLendTargets() async throws -> [MuseumLendTarget]
    func lendToMuseum(borrower: String, thing: String, title: String, kind: String, artItemID: String, days: Int) async throws -> MuseumLendAnswer
    func museumLoans() async throws -> MuseumLoansRead
    func likeMuseum(owner: String) async throws
    func sponsorCompanyCard(owner: String, company: String) async throws -> SponsorCompanyCard
}

extension LateGameService {
    func newPlayerState() async throws -> NewPlayerStateRead { throw OnlineError.offline }
    func sponsorRoom(owner: String) async throws -> SponsorRoomRead { throw OnlineError.offline }
    func museumVisitors() async throws -> MuseumVisitors { throw OnlineError.offline }
    func landmarks(country: String, city: String) async throws -> [LandmarkRow] { throw OnlineError.offline }
    func landmarkFunding(country: String, city: String) async throws -> [LandmarkFundingRow] { throw OnlineError.offline }
    func cityEvents(country: String, city: String) async throws -> [CityEventRow] { throw OnlineError.offline }
    func visitStand(event: String, owner: String) async throws { throw OnlineError.offline }
    func helpfulRanking() async throws -> HelpfulRead { throw OnlineError.offline }
    func sponsorships() async throws -> SponsorshipsRead { throw OnlineError.offline }
    func museums(country: String?) async throws -> [MuseumListing] { throw OnlineError.offline }
    func visitMuseum(owner: String) async throws -> MuseumListing { throw OnlineError.offline }
    func museumLendTargets() async throws -> [MuseumLendTarget] { throw OnlineError.offline }
    func lendToMuseum(borrower: String, thing: String, title: String, kind: String, artItemID: String, days: Int) async throws -> MuseumLendAnswer { throw OnlineError.offline }
    func museumLoans() async throws -> MuseumLoansRead { throw OnlineError.offline }
    func likeMuseum(owner: String) async throws { throw OnlineError.offline }
    func sponsorCompanyCard(owner: String, company: String) async throws -> SponsorCompanyCard { throw OnlineError.offline }
}

extension SupabaseOnlineService {
    func newPlayerState() async throws -> NewPlayerStateRead {
        try decode(NewPlayerStateRead.self, try await rpcData("new_player_state", read: true))
    }

    func sponsorRoom(owner: String) async throws -> SponsorRoomRead {
        try decode(SponsorRoomRead.self, try await rpcData("sponsor_room", ["p_owner": owner], read: true))
    }

    func museumVisitors() async throws -> MuseumVisitors {
        try decode(MuseumVisitors.self, try await rpcData("my_museum_visits", read: true))
    }

    func landmarks(country: String, city: String) async throws -> [LandmarkRow] {
        try decode([LandmarkRow].self, try await rpcData("landmarks_read", ["p_country": country, "p_city": city], read: true))
    }

    func landmarkFunding(country: String, city: String) async throws -> [LandmarkFundingRow] {
        try decode([LandmarkFundingRow].self, try await rpcData("funding_read", ["p_country": country, "p_city": city], read: true))
            .filter { ["stadium", "bridge", "airport"].contains($0.kind) }
    }

    func cityEvents(country: String, city: String) async throws -> [CityEventRow] {
        try decode([CityEventRow].self, try await rpcData("city_events", ["p_country": country, "p_city": city], read: true))
    }

    func visitStand(event: String, owner: String) async throws {
        _ = try await rpcData("event_visit", ["p_event": event, "p_owner": owner])
    }

    func helpfulRanking() async throws -> HelpfulRead {
        try decode(HelpfulRead.self, try await rpcData("helpful_ranking", ["p_limit": 50], read: true))
    }

    func sponsorships() async throws -> SponsorshipsRead {
        try decode(SponsorshipsRead.self, try await rpcData("my_sponsorships", read: true))
    }

    func museums(country: String?) async throws -> [MuseumListing] {
        try decode([MuseumListing].self, try await rpcData("museum_browse", ["p_country": country.map { (c: String) -> Any in c } ?? NSNull()], read: true))
    }

    func visitMuseum(owner: String) async throws -> MuseumListing {
        try decode(MuseumListing.self, try await rpcData("museum_visit", ["p_owner": owner]))
    }

    func museumLendTargets() async throws -> [MuseumLendTarget] {
        try decode([MuseumLendTarget].self, try await rpcData("museum_lend_targets", read: true))
    }

    func lendToMuseum(borrower: String, thing: String, title: String, kind: String, artItemID: String, days: Int) async throws -> MuseumLendAnswer {
        try decode(MuseumLendAnswer.self, try await rpcData("museum_lend", ["p_borrower": borrower, "p_thing": thing, "p_title": title, "p_kind": kind,
                                                                            "p_art": artItemID, "p_days": days]))
    }

    func likeMuseum(owner: String) async throws {
        _ = try await rpcData("museum_like", ["p_owner": owner])
    }

    func sponsorCompanyCard(owner: String, company: String) async throws -> SponsorCompanyCard {
        try decode(SponsorCompanyCard.self, try await rpcData("sponsor_company_card", ["p_owner": owner, "p_company": company], read: true))
    }

    func museumLoans() async throws -> MuseumLoansRead {
        try decode(MuseumLoansRead.self, try await rpcData("my_museum_loans", read: true))
    }
}

enum LateGameWire {
    static func message(_ key: String) -> String? {
        switch key {
        case "own_company": return "You cannot sponsor your own company."
        case "linked_account": return "Accounts that share a phone cannot help each other."
        case "bad_amount": return "That amount is outside the limits."
        case "money_back": return "This player sponsored you in the last 30 days, so money cannot go back."
        case "recipient_limit": return "This player cannot receive more this month."
        case "own_landmark": return "You funded this landmark, so you cannot supply it."
        case "no_open_stage": return "This landmark is finished."
        case "not_needed": return "This landmark does not need that material."
        case "no_room": return "There is no room for that here."
        case "bad_days": return "Lend it for 1, 2 or 4 weeks."
        case "already_lent": return "That piece is already lent."
        case "paid_ahead": return "Upkeep is already paid two months ahead."
        case "not_open": return "The landmark is not open yet."
        case "too_new": return "New players can host after the first 60 days."
        case "bad_day": return "Pick a day from 3 to 28 days ahead."
        case "bad_stands": return "That number of stands is not allowed."
        case "needs_stadium": return "More than 20 stands need an open stadium in the city."
        case "city_full": return "This city already has three events that week."
        case "full": return "All stands are taken."
        case "already_there": return "You already have a stand here."
        case "own_event": return "This is your own event."
        case "new_first": return "Newer companies choose first. Stands open to everyone two days before."
        case "starter_only": return "Starter places are for players in their first 60 days."
        case "starter_locked": return "A starter place cannot be sold for 90 days."
        case "invalid_company": return "That company cannot take part."
        default: return nil
        }
    }
}

@MainActor
enum LateGameOps {
    static func run(_ op: String, _ args: [String: JSONScalar], key: String = RequestKey.make(), store: GameStore, online: OnlineSession) async -> Result<RunOnceResult, OnlineError> {
        guard online.isSignedIn else { return .failure(.notSignedIn) }
        do {
            let result: RunOnceResult = try await OnlineBackend.shared.runOnce(key: key, op: op, args: args, device: DeviceIdentity.current)
            await online.bookSettlements(store: store)
            return .success(result)
        } catch let error as OnlineError {
            return .failure(error)
        } catch {
            return .failure(.busy)
        }
    }
}
