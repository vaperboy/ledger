import Foundation
import GameCore

struct CompanyLookShare: Codable, Equatable, Sendable {
    var id: String
    var logo: String
    var hue: String
    var mark: String
    var trade: String
}

struct ProfileExtras: Decodable, Equatable, Sendable {
    var netWorth: Double?
    var looks: [CompanyLookShare]
}

struct OfferTarget: Decodable, Equatable, Identifiable, Sendable {
    var kind: String
    var id: String
    var name: String
    var trade: String
    var currency: String
    var ask: Double?
    var share: Double
}

struct OfferTargets: Decodable, Equatable, Sendable {
    var currency: String
    var targets: [OfferTarget]
}

struct PrivateOffer: Decodable, Equatable, Identifiable, Sendable {
    var id: String
    var kind: String
    var target: String
    var title: String
    var selling: Bool
    var status: String
    var currency: String
    var amount: Double
    var counter: Double?
    var otherName: String
    var daysLeft: Int

    var isLive: Bool { ["open", "countered", "agreed"].contains(status) }
}

struct BoardChanges: Decodable, Equatable, Sendable {
    var netWorth: [String: Int] = [:]
    var tradingResult: [String: Int] = [:]
}

extension SupabaseOnlineService {
    func profileExtras(id: String) async throws -> ProfileExtras {
        try decode(ProfileExtras.self, try await rpcData("player_profile_extras", ["p_player": id], read: true))
    }

    func shareCompanyLooks(_ looks: [CompanyLookShare]) async throws {
        let rows: [[String: String]] = looks.map { (l: CompanyLookShare) -> [String: String] in
            ["id": l.id, "logo": l.logo, "hue": l.hue, "mark": l.mark, "trade": l.trade]
        }
        _ = try await rpcData("share_company_looks", ["p_looks": rows])
    }

    func offerTargets(id: String) async throws -> OfferTargets {
        try decode(OfferTargets.self, try await rpcData("offer_targets", ["p_player": id], read: true))
    }

    func privateOffers() async throws -> [PrivateOffer] {
        try decode([PrivateOffer].self, try await rpcData("read_private_offers"))
    }

    func friendLeaderboard() async throws -> [LeaderboardRow] {
        try decode([LeaderboardRow].self, try await rpcData("read_friend_leaderboard", read: true))
    }

    func boardChanges(scope: String) async throws -> BoardChanges {
        try decode(BoardChanges.self, try await rpcData("read_board_changes", ["p_scope": scope]))
    }
}
