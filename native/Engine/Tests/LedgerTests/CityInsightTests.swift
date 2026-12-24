import XCTest
import GameCore
import Countries
import Property
@testable import Simulation

final class CityInsightTests: XCTestCase {
    private func read() throws -> CityMapRead {
        let e = try BuildTestSupport.engine()
        return try XCTUnwrap(e.cityMap(cityID: e.state.player.cityID))
    }

    func testEveryReasonComesFromTheTownAndStaysShort() throws {
        let read = try read()
        for place in read.places.prefix(60) {
            let reasons = CityInsight.reasons(for: place.id, in: read)
            XCTAssertLessThanOrEqual(reasons.count, 4, place.id)
            XCTAssertFalse(reasons.contains { $0.text.isEmpty }, place.id)
            if place.place.floorM2 > 0 { XCTAssertFalse(reasons.isEmpty, place.id) }
        }
        XCTAssertTrue(CityInsight.reasons(for: "nowhere", in: read).isEmpty)
    }

    func testHeatRunsFromLeastToMost() throws {
        let read = try read()
        let heat = CityInsight.heat(.customers, places: read.places)
        XCTAssertEqual(heat.count, read.places.count)
        let busiest = try XCTUnwrap(read.places.max { $0.place.footfall < $1.place.footfall })
        let quietest = try XCTUnwrap(read.places.min { $0.place.footfall < $1.place.footfall })
        XCTAssertGreaterThan(heat[busiest.id] ?? 0, heat[quietest.id] ?? 1)
        XCTAssertTrue(heat.values.allSatisfy { $0 >= 0 && $0 <= 1 })
    }

    func testFreeAndNoiseOnlyMarkWhatTheyName() throws {
        let read = try read()
        let free = CityInsight.heat(.free, places: read.places)
        XCTAssertEqual(Set(free.keys), Set(read.places.filter { $0.status == .free }.map(\.id)))
        let noise = CityInsight.heat(.noise, places: read.places)
        XCTAssertTrue(noise.keys.allSatisfy { id in read.place(id)?.place.kind == .warehouse || read.place(id)?.holder?.trade != nil })
    }
}
