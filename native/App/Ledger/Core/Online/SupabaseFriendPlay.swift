import Foundation
import Simulation

private struct InviteRow: Decodable {
    var token: String?
}

private struct RaceRow: Decodable {
    var id: String
    var name: String
    var growth: Double
    var weeks: Int?
}

extension SupabaseOnlineService {
    func raceEntries(week: Int, day: Int, friends: [PlayerProfile]) async throws -> [RaceEntry] {
        let rows: [RaceRow] = try decode([RaceRow].self, try await rpcData("read_race", ["p_week": week]))
        return rows.map { (r: RaceRow) -> RaceEntry in RaceEntry(id: r.id, name: r.name, growth: r.growth, weeks: r.weeks) }
    }

    func waitingFriends() async throws -> [WaitingFriend] {
        try decode([WaitingFriend].self, try await rpcData("friends_not_counted", read: true))
    }

    func raceStake(week: Int) async throws -> RaceStake {
        try decode(RaceStake.self, try await rpcData("read_race_stake", ["p_week": week], read: true))
    }

    func groupContributions(week: Int, day: Int, friends: [PlayerProfile]) async throws -> [Double] {
        try decode([Double].self, try await rpcData("read_goal_units", ["p_week": week]))
    }

    func submitRaceScore(week: Int, growth: Double, gameWeek: Int) async throws {
        guard growth.isFinite else { return }
        _ = try await rpcData("submit_race_score", ["p_week": week, "p_growth": growth, "p_game_week": gameWeek])
    }

    func submitGoalUnits(week: Int, units: Double, gameWeek: Int) async throws {
        guard units.isFinite else { return }
        _ = try await rpcData("submit_goal_units", ["p_week": week, "p_units": units, "p_game_week": gameWeek])
    }

    func claimGoalReward(week: Int) async throws -> Bool {
        try decode(Bool.self, try await rpcData("claim_friend_goal", ["p_week": week]))
    }

    func inviteToken() async throws -> String? {
        try decode(InviteRow.self, try await rpcData("my_friend_invite")).token
    }

    func renewInvite() async throws -> String? {
        try decode(InviteRow.self, try await rpcData("renew_friend_invite")).token
    }

    func revokeInvite() async throws { _ = try await rpcData("revoke_friend_invite") }

    func profile(inviteToken: String) async throws -> PlayerProfile {
        try decode(PlayerProfile.self, try await rpcData("friend_invite_profile", ["p_token": inviteToken]))
    }

    func challenges() async throws -> [FriendChallenge] {
        try decode([FriendChallenge].self, try await rpcData("read_friend_challenges"))
    }

    func sendChallenge(to playerID: String, goal: ChallengeGoal) async throws {
        _ = try await rpcData("send_friend_challenge", ["p_to": playerID, "p_goal": goal.rawValue])
    }

    func answerChallenge(_ id: String, accept: Bool) async throws {
        _ = try await rpcData("answer_friend_challenge", ["p_id": id, "p_accept": accept])
    }

    func cancelChallenge(_ id: String) async throws { _ = try await rpcData("cancel_friend_challenge", ["p_id": id]) }

    func sendGift(to playerID: String, item: ArtifactItem, fromName: String) async throws {
        _ = try await rpcData("send_friend_gift", ["p_to": playerID, "p_def_id": item.defID, "p_serial": item.serial])
    }

    func receivedGifts() async throws -> [GiftRecord] {
        try decode([GiftRecord].self, try await rpcData("received_friend_gifts"))
    }

    func acknowledgeGifts(_ ids: [String]) async throws {
        guard !ids.isEmpty else { return }
        _ = try await rpcData("accept_friend_gifts", ["p_ids": ids])
    }

    func sendPassNotice(to playerIDs: [String], text: String) async throws {
        guard !playerIDs.isEmpty else { return }
        _ = try await rpcData("send_pass_notices", ["p_to": playerIDs])
    }

    func passNotices() async throws -> [String] {
        try decode([String].self, try await rpcData("take_pass_notices"))
    }
}
