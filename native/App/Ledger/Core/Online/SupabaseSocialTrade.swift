import Foundation
import GameCore
import Simulation

struct CompanyLookShare: Codable, Equatable, Sendable {
    var id: String
    var logo: String
    var hue: String
    var mark: String
    var trade: String
    var sign: String? = nil
    var lettering: String? = nil

    var signStyle: SignStyle { SignStyle(rawValue: sign ?? "") ?? .board }
    var signLettering: SignLettering { SignLettering(rawValue: lettering ?? "") ?? .clean }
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

extension SupabaseOnlineService {
    func profileExtras(id: String) async throws -> ProfileExtras {
        try decode(ProfileExtras.self, try await rpcData("player_profile_extras", ["p_player": id], read: true))
    }

    func shareCompanyLooks(_ looks: [CompanyLookShare]) async throws {
        let rows: [[String: String]] = looks.map { (l: CompanyLookShare) -> [String: String] in
            ["id": l.id, "logo": l.logo, "hue": l.hue, "mark": l.mark, "trade": l.trade, "sign": l.signStyle.rawValue, "lettering": l.signLettering.rawValue]
        }
        _ = try await rpcData("share_company_looks", ["p_looks": rows])
    }

    func offerTargets(id: String) async throws -> OfferTargets {
        try decode(OfferTargets.self, try await rpcData("offer_targets", ["p_player": id], read: true))
    }

    func privateOffers() async throws -> [PrivateOffer] {
        try decode([PrivateOffer].self, try await rpcData("read_private_offers"))
    }
}
