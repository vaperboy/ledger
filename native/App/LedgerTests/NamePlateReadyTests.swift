import XCTest
import Simulation
@testable import Ledger

@MainActor
final class NamePlateReadyTests: XCTestCase {
    func testAPreparedPlateNeedsNoPictureWorkOnTheMainThread() async throws {
        let plates: [SeasonReward] = SeasonRewards.all.filter { (r: SeasonReward) -> Bool in r.kind == .namePlate }
        let source: ArtSource = try XCTUnwrap(plates.compactMap { (r: SeasonReward) -> ArtSource? in CosmeticArt.source(r) }.first)
        await ArtTone.prepare(source)
        XCTAssertNotNil(ArtTone.prepared(source))
    }
}
