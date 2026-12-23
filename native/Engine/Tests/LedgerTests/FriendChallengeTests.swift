import XCTest
@testable import Simulation

final class FriendChallengeTests: XCTestCase {
    private func challenge(_ id: String, _ status: String, sentByMe: Bool = false, started: Bool = true, ended: Bool = false,
                           yours: Double? = nil, theirs: Double? = nil, result: String = "", gold: Int = 0) -> FriendChallenge {
        FriendChallenge(id: id, friendID: "AB-" + id, friendName: id, goal: "sales", status: status, sentByMe: sentByMe, started: started, ended: ended,
                        yours: yours, theirs: theirs, result: result, gold: gold)
    }

    func testStandingFollowsStatusAndScores() {
        XCTAssertEqual(challenge("a", "pending", sentByMe: true).standing, .sent)
        XCTAssertEqual(challenge("a", "pending").standing, .incoming)
        XCTAssertEqual(challenge("a", "accepted", started: false).standing, .upcoming)
        XCTAssertEqual(challenge("a", "accepted", yours: 5, theirs: 3).standing, .ahead)
        XCTAssertEqual(challenge("a", "accepted", theirs: 3).standing, .behind)
        XCTAssertEqual(challenge("a", "accepted").standing, .level)
        XCTAssertEqual(challenge("a", "accepted", ended: true, yours: 5).standing, .deciding)
        XCTAssertEqual(challenge("a", "done", result: "won").standing, .won)
        XCTAssertEqual(challenge("a", "done", result: "lost").standing, .lost)
        XCTAssertEqual(challenge("a", "done", result: "draw").standing, .draw)
        XCTAssertEqual(challenge("a", "cancelled").standing, .closed)
    }

    func testOnlyOneOpenChallengePerFriendAndRewardsComeFirst() {
        let list = [challenge("done", "done", result: "lost"), challenge("live", "accepted"), challenge("in", "pending"),
                    challenge("win", "done", result: "won", gold: 2)]
        XCTAssertEqual(ChallengeRules.ordered(list).map(\.id), ["win", "in", "live", "done"])
        XCTAssertEqual(ChallengeRules.open(with: "ab-live", in: list)?.id, "live")
        XCTAssertNil(ChallengeRules.open(with: "AB-done", in: list))
    }

    func testTheServersAnswerDecodes() throws {
        let json = #"[{"id":"x","friendID":"f","friendName":"Bo","goal":"growth","status":"pending","week":null,"sentByMe":false,"started":false,"ended":false,"yours":null,"theirs":null,"result":"","gold":0}]"#
        let list = try JSONDecoder().decode([FriendChallenge].self, from: Data(json.utf8))
        XCTAssertEqual(list.first?.kind, .growth)
        XCTAssertEqual(list.first?.standing, .incoming)
    }

    func testTheLeadNeedsBothFigures() {
        XCTAssertEqual(CompareLead.of(2, 1), .mine)
        XCTAssertEqual(CompareLead.of(1, 2), .theirs)
        XCTAssertEqual(CompareLead.of(1, 1), CompareLead.none)
        XCTAssertEqual(CompareLead.of(nil, 2), CompareLead.none)
    }
}
