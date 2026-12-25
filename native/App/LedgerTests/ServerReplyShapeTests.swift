import XCTest
@testable import Ledger

@MainActor
final class ServerReplyShapeTests: XCTestCase {
    private func actions(holder: String) -> OnlineActions {
        let (service, _) = FeedbackFixtures.service { _ in (Data(#"{"holder":"\#(holder)","epoch":2,"since":1,"idleSeconds":5,"now":10}"#.utf8), 200) }
        return OnlineActions(service: service)
    }

    func testTheLeaseIsMineWhenTheServerSaysMe() async {
        let actions = actions(holder: "me")
        await actions.claim()
        XCTAssertFalse(actions.leaseHeldElsewhere)
    }

    func testTheLeaseIsElsewhereWhenTheServerSaysOther() async {
        let actions = actions(holder: "other")
        await actions.claim()
        XCTAssertTrue(actions.leaseHeldElsewhere)
    }

    func testTheClaimReadsTheIdleSeconds() throws {
        let claim = try SupabaseWire.makeDecoder().decode(DeviceClaim.self, from: Data(#"{"holder":"me","epoch":1,"idleSeconds":5,"now":10}"#.utf8))
        XCTAssertEqual(claim.idleSeconds, 5)
    }
}
