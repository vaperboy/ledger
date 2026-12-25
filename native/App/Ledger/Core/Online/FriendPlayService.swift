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
    func submitRaceScore(week: Int, growth: Double, gameWeek: Int) async throws
    func submitGoalUnits(week: Int, units: Double, gameWeek: Int) async throws
    func claimGoalReward(week: Int) async throws -> Bool
    func inviteToken() async throws -> String?
    func renewInvite() async throws -> String?
    func revokeInvite() async throws
    func profile(inviteToken: String) async throws -> PlayerProfile
    func challenges() async throws -> [FriendChallenge]
    func sendChallenge(to playerID: String, goal: ChallengeGoal) async throws
    func answerChallenge(_ id: String, accept: Bool) async throws
    func cancelChallenge(_ id: String) async throws
    func waitingFriends() async throws -> [WaitingFriend]
    func raceStake(week: Int) async throws -> RaceStake
}

extension FriendPlayService {
    func waitingFriends() async throws -> [WaitingFriend] { [] }
    func raceStake(week: Int) async throws -> RaceStake { throw OnlineError.offline }
    func raceEntries(week: Int, day: Int, friends: [PlayerProfile]) async throws -> [RaceEntry] { [] }
    func groupContributions(week: Int, day: Int, friends: [PlayerProfile]) async throws -> [Double] { [] }
    func sendGift(to playerID: String, item: ArtifactItem, fromName: String) async throws { throw OnlineError.offline }
    func receivedGifts() async throws -> [GiftRecord] { [] }
    func acknowledgeGifts(_ ids: [String]) async throws {}
    func sendPassNotice(to playerIDs: [String], text: String) async throws {}
    func passNotices() async throws -> [String] { [] }
    func submitRaceScore(week: Int, growth: Double, gameWeek: Int) async throws {}
    func submitGoalUnits(week: Int, units: Double, gameWeek: Int) async throws {}
    func claimGoalReward(week: Int) async throws -> Bool { true }
    func inviteToken() async throws -> String? { nil }
    func renewInvite() async throws -> String? { throw OnlineError.offline }
    func revokeInvite() async throws { throw OnlineError.offline }
    func profile(inviteToken: String) async throws -> PlayerProfile { throw OnlineError.notFound }
    func challenges() async throws -> [FriendChallenge] { [] }
    func sendChallenge(to playerID: String, goal: ChallengeGoal) async throws { throw OnlineError.offline }
    func answerChallenge(_ id: String, accept: Bool) async throws { throw OnlineError.offline }
    func cancelChallenge(_ id: String) async throws { throw OnlineError.offline }
}

extension MockOnlineService {
    func sendGift(to playerID: String, item: ArtifactItem, fromName: String) async throws {
        guard await currentAccount() != nil else { throw OnlineError.notSignedIn }
        let overview: FriendsOverview = try await friends()
        guard overview.friends.contains(where: { (p: PlayerProfile) -> Bool in p.id == playerID }) else { throw OnlineError.notFound }
    }
}
