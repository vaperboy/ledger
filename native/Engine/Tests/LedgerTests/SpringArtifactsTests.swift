import XCTest
import Simulation

final class SpringArtifactsTests: XCTestCase {
    private var spring: [ArtifactDef] { ArtifactCatalog.defs.filter { $0.id.hasPrefix("s2.") } }

    func testSeasonTwoFollowsSeasonOneByHalfAYear() throws {
        let first: Int = try XCTUnwrap(SeasonCatalog.startDay(of: 1))
        XCTAssertEqual(SeasonCatalog.startDay(of: 2), first + SeasonPass.seasonDays)
        XCTAssertEqual(SeasonCatalog.number(onDay: first + SeasonPass.seasonDays), 2)
    }

    func testEverySeasonTwoRewardArtifactIsDefined() {
        for def in SeasonCatalog.def(2)?.rewards ?? [] where def.kind == .artifact {
            XCTAssertNotNil(ArtifactCatalog.def(def.id), def.id)
        }
        XCTAssertEqual(spring.count, 32)
    }

    func testLuxPiecesAreTheRarestAndSpringStaysHiddenUntilItsSeason() throws {
        let lux: [ArtifactDef] = spring.filter { $0.id.hasPrefix("s2.lux.") }
        XCTAssertEqual(lux.count, 16)
        XCTAssertTrue(lux.allSatisfy { $0.rarity >= .epic })
        let first: Int = try XCTUnwrap(SeasonCatalog.startDay(of: 1))
        let before: Int = first + SeasonPass.seasonDays - 1
        XCTAssertTrue(ArtifactCatalog.defs(of: .legendary, today: before).allSatisfy { !$0.id.hasPrefix("s2.") })
        XCTAssertTrue(ArtifactCatalog.defs(of: .legendary, today: before + 1).contains { $0.id == "s2.lux.yacht" })
    }
}
