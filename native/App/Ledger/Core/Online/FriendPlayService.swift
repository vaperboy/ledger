import Foundation
import Simulation

struct GiftRecord: Codable, Equatable, Identifiable, Sendable {
    var id: String
    var fromName: String
    var defID: String
    var serial: Int
}

protocol FriendPlayService: Sendable {
    func raceEntries(week: Int, day: Int, friends: [PlayerProfile]) async throws -> [RaceEntry]
    func groupContributions(week: Int, day: Int, friends: [PlayerProfile]) async throws -> [Double]
    func sendGift(to playerID: String, item: ArtifactItem, fromName: String) async throws
    func receivedGifts() async throws -> [GiftRecord]
    func acknowledgeGifts(_ ids: [String]) async throws
    func sendPassNotice(to playerIDs: [String], text: String) async throws
    func passNotices() async throws -> [String]
    func submitRaceScore(week: Int, growth: Double) async throws
    func submitGoalUnits(week: Int, units: Double) async throws
    func claimGoalReward(week: Int) async throws -> Bool
}

extension FriendPlayService {
    func raceEntries(week: Int, day: Int, friends: [PlayerProfile]) async throws -> [RaceEntry] { [] }
    func groupContributions(week: Int, day: Int, friends: [PlayerProfile]) async throws -> [Double] { [] }
    func sendGift(to playerID: String, item: ArtifactItem, fromName: String) async throws { throw OnlineError.offline }
    func receivedGifts() async throws -> [GiftRecord] { [] }
    func acknowledgeGifts(_ ids: [String]) async throws {}
    func sendPassNotice(to playerIDs: [String], text: String) async throws {}
    func passNotices() async throws -> [String] { [] }
    func submitRaceScore(week: Int, growth: Double) async throws {}
    func submitGoalUnits(week: Int, units: Double) async throws {}
    func claimGoalReward(week: Int) async throws -> Bool { true }
}

extension MockOnlineService {
    func sendGift(to playerID: String, item: ArtifactItem, fromName: String) async throws {
        guard await currentAccount() != nil else { throw OnlineError.notSignedIn }
        let overview: FriendsOverview = try await friends()
        guard overview.friends.contains(where: { (p: PlayerProfile) -> Bool in p.id == playerID }) else { throw OnlineError.notFound }
    }
}
