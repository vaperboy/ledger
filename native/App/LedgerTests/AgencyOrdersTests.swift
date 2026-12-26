import XCTest
import Businesses
@testable import Ledger

final class AgencyOrdersTests: XCTestCase {
    func testAServerAnswerBecomesABid() throws {
        let json = #"{"briefID":"b","repeated":false,"bids":[{"id":"o1","agency":"North Ads","nerve":"mixed","price":85000,"quality":80,"rating":null,"ratings":0,"jobs":3},{"id":"o2","agency":"X","nerve":"wild","price":1,"quality":1,"rating":4,"ratings":1,"jobs":1},{"id":"o3","agency":"Old","nerve":"safe","price":5,"quality":1,"rating":null,"ratings":0}]}"#
        let bids: [Agencies.Bid] = try JSONDecoder().decode(AgencyBriefWire.self, from: Data(json.utf8)).bids.compactMap(\.bid)
        XCTAssertEqual(bids, [Agencies.Bid(id: "o1", agency: "North Ads", nerve: .mixed, price: 85000, quality: 80, jobs: 3)])
    }
}
