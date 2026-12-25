import XCTest
@testable import Simulation

final class LookTradeTests: XCTestCase {

    override func setUp() { SeasonStartForTests.runningNow() }
    override func tearDown() { SeasonStartForTests.usual() }
    private func migration() throws -> String {
        let root: URL = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        return try String(contentsOf: root.appendingPathComponent("supabase/migrations/0375_look_market.sql"), encoding: .utf8)
    }

    private func values(_ table: String, in sql: String) -> [String] {
        guard let start = sql.range(of: "insert into private.\(table) "), let end = sql.range(of: ";", range: start.upperBound..<sql.endIndex) else { return [] }
        return sql[start.upperBound..<end.lowerBound].components(separatedBy: "'").enumerated().filter { $0.offset % 2 == 1 }.map(\.element)
    }

    func testTheAppAndTheServerTradeTheSameLooks() throws {
        let sql: String = try migration()
        XCTAssertFalse(LookTrade.sources.isEmpty)
        XCTAssertEqual(Set(values("look_trade_sources", in: sql)), Set(LookTrade.sources))
        XCTAssertEqual(Set(values("look_trade_kinds", in: sql)), Set(LookTrade.kinds))
    }

    func testBoughtAndBoxedLooksCanBeSold() {
        for id in ["outfit.aviator", "gold.flair.bull", "outfit.astronaut", "card.burgundy", "hair.afro", "screen.citynight"] { XCTAssertTrue(LookTrade.trades(id), id) }
        XCTAssertTrue(EventBoxes.cosmetics.contains { LookTrade.trades($0) })
    }

    func testThingsEarnedAsProofCannotBeSold() {
        XCTAssertFalse(LookTrade.trades("gold.flair.tester"))
        XCTAssertFalse(LookTrade.trades("gold.flair.club.202612"))
        XCTAssertFalse(LookTrade.trades("outfit.hoodie"))
        XCTAssertFalse(LookTrade.trades("no.such.look"))
        for c in GoldCosmetics.everything where [.collection, .plan, .gift, .free, .level, .rank, .mission, .season].contains(c.source) { XCTAssertFalse(LookTrade.trades(c), c.id) }
        for c in GoldCosmetics.retired { XCTAssertFalse(LookTrade.trades(c), c.id) }
        for r in SeasonRewards.everything { XCTAssertFalse(LookTrade.trades(r.id), r.id) }
        for c in GoldCosmetics.everything where c.item.kind == .badge { XCTAssertFalse(LookTrade.trades(c), c.id) }
    }

    func testTheFeeRoundsUpAndNeverPassesThePrice() {
        XCTAssertEqual(LookTrade.fee(on: 50, percent: 5), 3)
        XCTAssertEqual(LookTrade.fee(on: 60, percent: 5), 3)
        XCTAssertEqual(LookTrade.fee(on: 61, percent: 5), 4)
        XCTAssertEqual(LookTrade.fee(on: 1, percent: 5), 1)
        XCTAssertEqual(LookTrade.fee(on: 0, percent: 5), 0)
    }

    func testASoldLookLeavesEveryOutfit() {
        var pass = SeasonPass(today: 0)
        pass.owned = ["gold.flair.bull", "card.burgundy"]
        pass.equipped = ["richListFlair": "gold.flair.bull", "bankCard": "card.burgundy"]
        pass.otherLooks = ["second": ["richListFlair": "gold.flair.bull"]]
        pass.part(with: LookTrade.gone(listed: ["gold.flair.bull"], sold: nil, owned: ["card.burgundy"]))
        XCTAssertEqual(pass.owned, ["card.burgundy"])
        XCTAssertEqual(pass.equipped, ["bankCard": "card.burgundy"])
        XCTAssertEqual(pass.otherLooks?["second"], [:])
    }

    func testALookBoughtBackIsNotTakenAway() {
        XCTAssertEqual(LookTrade.gone(listed: [], sold: ["hair.afro"], owned: ["hair.afro"]), [])
        XCTAssertEqual(LookTrade.gone(listed: nil, sold: nil, owned: ["hair.afro"]), [])
    }
}
