import Foundation

struct ServerElection: Decodable, Equatable, Sendable {
    struct Promise: Decodable, Equatable, Sendable { var kind: String; var value: Double; var kept: Bool }
    struct Candidate: Decodable, Equatable, Identifiable, Sendable {
        var id: String
        var name: String
        var manifesto: String
        var promises: [Promise]
        var level: Int?
        var convictions: Int
        var votes: Int?
    }
    struct Election: Decodable, Equatable, Identifiable, Sendable {
        var id: String
        var office: String
        var status: String
        var nominateUntil: Date
        var votingUntil: Date
        var winnerID: String?
        var winnerName: String?
        var turnout: Int?
        var iVoted: Bool
        var canVote: Bool
        var canStand: Bool
        var candidates: [Candidate]
    }
    struct President: Decodable, Equatable, Sendable {
        var id: String
        var name: String
        var termEnd: Date
        var promises: [Promise]
    }
    var country: String
    var election: Election?
    var president: President?
}

struct ServerCountry: Decodable, Equatable, Sendable {
    var country: String
    var treasury: Double
    var transferTax: Double
    var gainsTax: Double
    var isPresident: Bool?
}

extension SupabaseOnlineService {
    func electionState(country: String? = nil) async throws -> ServerElection {
        var params: [String: Any] = [:]
        if let country { params["p_country"] = country }
        return try decode(ServerElection.self, try await rpcData("election_state", params))
    }

    func standForElection(_ electionID: String, manifesto: String, promises: [(kind: String, value: Double)]) async throws {
        let list: [[String: Any]] = promises.map { (p: (kind: String, value: Double)) -> [String: Any] in ["kind": p.kind, "value": p.value] }
        _ = try await rpcData("stand_for_election", ["p_election": electionID, "p_manifesto": String(manifesto.prefix(300)), "p_promises": list])
    }

    func withdrawCandidacy(_ electionID: String) async throws { _ = try await rpcData("withdraw_candidacy", ["p_election": electionID]) }

    func countryOverview(_ country: String) async throws -> ServerCountry { try decode(ServerCountry.self, try await rpcData("country_overview", ["p_country": country])) }

    func setCountryPolicy(country: String, transferTax: Double, gainsTax: Double) async throws {
        _ = try await rpcData("set_country_policy", ["p_country": country, "p_transfer_tax": transferTax, "p_gains_tax": gainsTax])
    }
}
