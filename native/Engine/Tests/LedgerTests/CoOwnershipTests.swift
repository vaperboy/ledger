import XCTest
import GameCore
import Countries
import Finance
import Businesses
@testable import Events
@testable import Simulation

final class CoOwnershipTests: XCTestCase {
    private typealias Stake = CoOwnership.Stake

    private func stake(_ id: String, _ shares: Double, since: Int = 0, you: Bool = false) -> Stake {
        Stake(id: id, name: id, shares: shares, since: since, isYou: you)
    }

    func testTheLargestShareholderIsTheChair() {
        let list = [stake("you", 30, you: true), stake("Ann", 45, since: 10), stake("Bob", 25, since: 4)]
        XCTAssertEqual(CoOwnership.chair(list)?.id, "Ann")
        XCTAssertFalse(CoOwnership.youRunOperations(list))
    }

    func testEqualHoldingsGoToTheEarlierShareholder() {
        let list = [stake("Ann", 40, since: 12), stake("Bob", 40, since: 3), stake("you", 20, you: true)]
        XCTAssertEqual(CoOwnership.chair(list)?.id, "Bob")
        let same = [stake("you", 50, since: 5, you: true), stake("Ann", 50, since: 5)]
        XCTAssertEqual(CoOwnership.chair(same)?.id, "you", "still equal: the one listed first")
    }

    func testASoleOwnerRunsEverything() {
        let list = [stake("you", 100, you: true)]
        XCTAssertTrue(CoOwnership.youRunOperations(list))
        XCTAssertFalse(CoOwnership.isShared(list))
        XCTAssertTrue(CoOwnership.passes(list, yes: ["you"]))
        XCTAssertFalse(CoOwnership.passes(list, yes: []))
    }

    func testAMajorityByShareWinsNotByHeads() {
        let list = [stake("you", 40, you: true), stake("Ann", 35), stake("Bob", 25)]
        XCTAssertTrue(CoOwnership.passes(list, yes: ["you", "Bob"]), "65 against 35")
        XCTAssertTrue(CoOwnership.passes(list, yes: ["Ann", "Bob"]), "60 against the chair's 40")
        XCTAssertFalse(CoOwnership.passes(list, yes: ["you"]), "40 is not a majority")
    }

    func testAnExactSplitFollowsTheChair() {
        let list = [stake("you", 50, since: 2, you: true), stake("Ann", 50, since: 9)]
        XCTAssertTrue(CoOwnership.passes(list, yes: ["you"]))
        XCTAssertFalse(CoOwnership.passes(list, yes: ["Ann"]))
        let ann = [stake("you", 50, since: 9, you: true), stake("Ann", 50, since: 2)]
        XCTAssertTrue(CoOwnership.passes(ann, yes: ["Ann"]))
        XCTAssertFalse(CoOwnership.passes(ann, yes: ["you"]))
    }

    func testPercentsAndTheRuleLine() {
        let list = [stake("you", 30, you: true), stake("Ann", 70)]
        XCTAssertEqual(CoOwnership.percent(list[1], in: list), 70, accuracy: 1e-9)
        XCTAssertTrue(CoOwnership.rule(list).hasPrefix("Ann runs it"))
        XCTAssertTrue(CoOwnership.rule([stake("you", 100, you: true)]).hasPrefix("You own it alone"))
    }

    func testStakesReadTheCapTableAndTheBoardVoteUsesThem() throws {
        var e = try GameEngine.newGame(countryCode: "UK", playerName: "T", seed: 5)
        var id = 0
        e.update { s, d, c in
            Ledger.move(&s, .me, 900_000_000, why: "funds")
            if case .success(let i) = CompanySetup.create(&s, tradeID: "cafe", cityID: s.player.cityID, data: d, context: c) { id = i }
            let i = s.companyIndex(id)!
            CapTable.issue(&s, i, newShares: CapTable.sharesForPercent(50, total: CapTable.table(s.companies[i]).total), to: "Ann", paid: 1000)
        }
        let co = e.state.company(id)!
        let list = CoOwnership.stakes(co, youName: "T")
        XCTAssertEqual(list.count, 2)
        XCTAssertEqual(list[0].shares, list[1].shares, accuracy: 1, "an even split")
        XCTAssertEqual(CoOwnership.chair(list)?.id, "you", "you founded it, so you are earlier")
    }

    func testTheRoomListsOwnersWithTheChairAndFreeSeats() throws {
        var e = try GameEngine.newGame(countryCode: "UK", playerName: "T", seed: 5)
        var id = 0
        e.update { s, d, c in
            Ledger.move(&s, .me, 900_000_000, why: "funds")
            if case .success(let i) = CompanySetup.create(&s, tradeID: "cafe", cityID: s.player.cityID, data: d, context: c) { id = i }
            let i = s.companyIndex(id)!
            CapTable.issue(&s, i, newShares: CapTable.sharesForPercent(10, total: CapTable.table(s.companies[i]).total), to: "Ann", paid: 1000)
        }
        let key = ManagerModel.boardKey(e.state, e.state.company(id)!)
        let room = CoOwnership.room(e.state, key: key)
        XCTAssertTrue(room.shared)
        XCTAssertTrue(room.youRun)
        XCTAssertEqual(room.members.filter { $0.isChair }.count, 1)
        XCTAssertEqual(room.members.first { $0.isChair }?.name, "T")
        XCTAssertEqual(room.capacity, 5)
        XCTAssertEqual(room.empty, 5, "nobody sits yet")
        XCTAssertEqual(room.members.map { $0.name }, ["T"], "a 10% holder has no seat yet")
        XCTAssertEqual(room.invitees.map { $0.name }, ["Ann"], "10% is short of the 20% a seat needs")
    }

    func testAHolderBelowTheSeatLineIsInvitedNotSeated() throws {
        var e = try GameEngine.newGame(countryCode: "UK", playerName: "T", seed: 5)
        var id = 0
        e.update { s, d, c in
            Ledger.move(&s, .me, 900_000_000, why: "funds")
            if case .success(let i) = CompanySetup.create(&s, tradeID: "cafe", cityID: s.player.cityID, data: d, context: c) { id = i }
            let i = s.companyIndex(id)!
            CapTable.issue(&s, i, newShares: CapTable.sharesForPercent(15, total: CapTable.table(s.companies[i]).total), to: "Ann", paid: 1000)
        }
        let key = ManagerModel.boardKey(e.state, e.state.company(id)!)
        let room = CoOwnership.room(e.state, key: key)
        XCTAssertEqual(room.invitees.map { $0.name }, ["Ann"])
        XCTAssertFalse(room.members.contains { $0.name == "Ann" })
    }
}
