import XCTest
import Property
@testable import Ledger

@MainActor final class CityNeighbourTests: XCTestCase {
    func testABargainShowsHowFarBelowUsualItIs() {
        var item = CityBargainRead.Item(id: "a", sellerName: nil, closedCompany: nil, mine: false, kind: "goods", countryCode: "NO", good: "timber", assets: nil,
                                        quantity: 3, unitPrice: 64, usual: 100, ageYears: nil, expiresAt: 0)
        XCTAssertEqual(item.percentBelow, 36)
        item.usual = nil
        XCTAssertNil(item.percentBelow)
    }

    func testNewsNearYouNeverReadsAsALoss() throws {
        let json = #"{"placeID":"p","kind":"closed","address":"Kirkegata 3","distance":0,"at":1,"company":"Klart Syn"}"#
        let change = try JSONDecoder().decode(CityChange.self, from: Data(json.utf8))
        let words = CityNeighbourWords.changeTitle(change, engine: nil)
        XCTAssertEqual(words.0, "Klart Syn closed")
        XCTAssertEqual(words.1, "Kirkegata 3 is empty")
    }

    func testTheStandInKeepsTheChosenStyle() async throws {
        let service = MockOnlineService(suiteName: "test.style." + UUID().uuidString, key: "k", latencyMilliseconds: 0)
        try await service.cityStyle(place: "UK.london.1.2.3", style: "georgian")
        let read = try await service.cityBrowse(country: "UK", city: "london")
        XCTAssertEqual(read.holders.map(\.style), ["georgian"])
        XCTAssertEqual(read.cityHolders.map(\.mine), [true])
    }
}
