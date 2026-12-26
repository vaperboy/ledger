import XCTest
import GameCore
import Simulation
@testable import CharacterArt

final class OwnerLookTests: XCTestCase {
    private func days(_ profits: [Double], last: Int) -> [(day: Int, profit: Double)] {
        profits.enumerated().map { (day: last - profits.count + 1 + $0.offset, profit: $0.element) }
    }

    func testCalmUnlessSomethingReallyHappened() {
        XCTAssertEqual(OwnerMood.of(moneyTrouble: false, today: 40, milestoneDay: nil, dayProfits: []), .calm)
        XCTAssertEqual(OwnerMood.of(moneyTrouble: false, today: 40, milestoneDay: 20, dayProfits: days([1, 2, 3], last: 40)), .calm)
        XCTAssertEqual(OwnerMood.of(moneyTrouble: false, today: 40, milestoneDay: nil, dayProfits: days([9, 2, 3, 4, 5, 6, 7, 8], last: 40)), .calm)
    }

    func testSmileOnARecordDayProudAtAMilestoneWorriedInTrouble() {
        let record = days([1, 2, 3, 4, 5, 6, 7, 8], last: 40)
        XCTAssertEqual(OwnerMood.of(moneyTrouble: false, today: 40, milestoneDay: nil, dayProfits: record), .smile)
        XCTAssertEqual(OwnerMood.of(moneyTrouble: false, today: 40, milestoneDay: 40, dayProfits: record), .proud)
        XCTAssertEqual(OwnerMood.of(moneyTrouble: true, today: 40, milestoneDay: 40, dayProfits: record), .worried)
        XCTAssertEqual(OwnerMood.of(moneyTrouble: false, today: 44, milestoneDay: nil, dayProfits: record), .calm)
    }

    private func company(_ type: String, opened: Int, reputation: Double) -> Company {
        var company = Company(raw: [:])
        company.type = type
        company.status = .open
        company.openedWeek = opened
        company.reputation = reputation
        return company
    }

    func testAWorkHatIsEarnedOnlyByDoingWellInItsTrade() {
        XCTAssertEqual(HeadWear.earned([company("bakery", opened: 1, reputation: 60)], week: 5), ["hat.chef"])
        XCTAssertEqual(HeadWear.earned([company("bakery", opened: 3, reputation: 60)], week: 5), [])
        XCTAssertEqual(HeadWear.earned([company("bakery", opened: 1, reputation: 50)], week: 5), [])
        XCTAssertEqual(HeadWear.earned([company("cafe", opened: 1, reputation: 90)], week: 50), [])
    }

    func testEveryOfferedItemIsDrawnAndNothingSoldForGoldIsOffered() {
        let url = URL(fileURLWithPath: #filePath).resolvingSymlinksInPath().deletingLastPathComponent()
            .appendingPathComponent("../../../App/Ledger/Resources/Content/art/character/characters.json").standardized
        let art = CharacterManifest.decode(try! Data(contentsOf: url))!
        for item in HeadWear.all {
            if item.slot == .beard { XCTAssertTrue(art.has(item.id), item.id); continue }
            guard let drawn = art.head[item.id] else { XCTFail(item.id); continue }
            XCTAssertTrue(art.has(drawn.layer), item.id)
            XCTAssertEqual(drawn.source == "earned", item.isEarned, item.id)
            if !item.isEarned { XCTAssertEqual(drawn.rarity, "common", item.id) }
        }
    }
}
