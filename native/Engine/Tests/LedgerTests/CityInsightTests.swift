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
        XCTAssertTrue(CityInsight.heat(.traffic, places: read.places).isEmpty)
        for layer in CityLayer.allCases where layer != .traffic {
            let heat = CityInsight.heat(layer, places: read.places, money: 1_000_000)
            XCTAssertEqual(heat.count, read.places.count, layer.rawValue)
            XCTAssertTrue(heat.values.allSatisfy { [0, 0.5, 1].contains($0) }, layer.rawValue)
        }
        let free = CityInsight.heat(.free, places: read.places, money: .greatestFiniteMagnitude)
        XCTAssertEqual(Set(free.filter { $0.value == 1 }.keys), Set(read.places.filter { $0.status == .free }.map(\.id)))
        XCTAssertFalse(CityInsight.heat(.free, places: read.places, money: 0).contains { $0.value == 1 && (read.place($0.key)?.price ?? 0) > 0 })
        let noise = CityInsight.heat(.noise, places: read.places)
        XCTAssertTrue(noise.values.contains(1))
    }

    func testPricesJudgeTheRentYouWouldPayNotTheSalePrice() throws {
        let read = try read()
        let rentable = read.places.filter { $0.status == .free && $0.offer == nil && $0.place.floorM2 > 0 && $0.place.kind != .house }
        let perM2 = { (p: CityPlaceRead) in Double(p.monthlyRent) / Double(p.place.floorM2) }
        let cheapest = try XCTUnwrap(rentable.min { perM2($0) < perM2($1) })
        XCTAssertGreaterThan(cheapest.price, cheapest.monthlyRent)
        let heat = CityInsight.heat(.prices, places: read.places, money: Double(cheapest.monthlyRent))
        XCTAssertEqual(heat[cheapest.id], 1, "a building you can rent is not red for what it costs to buy")
        XCTAssertEqual(CityInsight.heat(.prices, places: read.places, money: 0)[cheapest.id], 0)
        let dearest = try XCTUnwrap(rentable.max { perM2($0) < perM2($1) })
        XCTAssertEqual(CityInsight.heat(.prices, places: read.places, money: .greatestFiniteMagnitude)[dearest.id], 0, "the dearest rent for its size is red")
    }
}
