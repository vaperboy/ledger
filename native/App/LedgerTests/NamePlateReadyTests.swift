import XCTest
import Simulation
@testable import Ledger

@MainActor
final class NamePlateReadyTests: XCTestCase {
    func testAPreparedPlateNeedsNoPictureWorkOnTheMainThread() async throws {
        let sold: [SeasonReward] = SeasonRewards.all + GoldCosmetics.retired.map { (g: GoldCosmetic) -> SeasonReward in g.item }
        let plates: [SeasonReward] = sold.filter { (r: SeasonReward) -> Bool in r.kind == .namePlate }
        let source: ArtSource = try XCTUnwrap(plates.compactMap { (r: SeasonReward) -> ArtSource? in CosmeticArt.source(r) }.first)
        await ArtTone.prepare(source)
        XCTAssertNotNil(ArtTone.prepared(source))
    }
}
