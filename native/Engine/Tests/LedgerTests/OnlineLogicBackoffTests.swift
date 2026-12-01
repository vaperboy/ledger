import XCTest
import OnlineLogic

final class OnlineLogicBackoffTests: XCTestCase {
    func testCeilingsDoubleAndCap() {
        let b = Backoff.write
        XCTAssertEqual(b.ceiling(attempt: 0), 1)
        XCTAssertEqual(b.ceiling(attempt: 1), 2)
        XCTAssertEqual(b.ceiling(attempt: 3), 8)
        XCTAssertEqual(b.ceiling(attempt: 4), 15)
        XCTAssertEqual(b.ceiling(attempt: 20), 15)
        XCTAssertEqual(Backoff.read.ceiling(attempt: 5), 4)
        XCTAssertEqual(Backoff.probe.ceiling(attempt: 9), 30)
    }

    func testJitterBounds() {
        let b = Backoff.read
        XCTAssertEqual(b.delay(attempt: 2, random: 0), 0)
        XCTAssertEqual(b.delay(attempt: 2, random: 0.5), 1)
        XCTAssertEqual(b.delay(attempt: 2, random: 1), 2)
    }

    func testClassification() {
        XCTAssertEqual(RetryPolicy.classify(status: nil, urlErrorCode: -1001, retryAfter: nil), .retry)
        XCTAssertEqual(RetryPolicy.classify(status: nil, urlErrorCode: -1009, retryAfter: nil), .retry)
        XCTAssertEqual(RetryPolicy.classify(status: nil, urlErrorCode: -1003, retryAfter: nil), .retry)
        XCTAssertEqual(RetryPolicy.classify(status: nil, urlErrorCode: -999, retryAfter: nil), .fail)
        for s in [408, 425, 500, 502, 503, 504] {
            XCTAssertEqual(RetryPolicy.classify(status: s, urlErrorCode: nil, retryAfter: nil), .retry)
        }
        XCTAssertEqual(RetryPolicy.classify(status: 429, urlErrorCode: nil, retryAfter: 5), .retryAfter(5))
        XCTAssertEqual(RetryPolicy.classify(status: 429, urlErrorCode: nil, retryAfter: 120), .retry)
        XCTAssertEqual(RetryPolicy.classify(status: 429, urlErrorCode: nil, retryAfter: nil), .retry)
        XCTAssertEqual(RetryPolicy.classify(status: 401, urlErrorCode: nil, retryAfter: nil), .auth)
        XCTAssertEqual(RetryPolicy.classify(status: 400, urlErrorCode: nil, retryAfter: nil), .fail)
        XCTAssertEqual(RetryPolicy.classify(status: 409, urlErrorCode: nil, retryAfter: nil), .fail)
    }

    func testAttemptsAndRepeatSafety() {
        XCTAssertEqual(RetryPolicy.attempts(keyed: false, isRead: true), 3)
        XCTAssertEqual(RetryPolicy.attempts(keyed: true, isRead: false), 5)
        XCTAssertEqual(RetryPolicy.attempts(keyed: false, isRead: false), 1)
        XCTAssertTrue(RetryPolicy.safeToRepeat(method: "GET", keyed: false, sent: true))
        XCTAssertTrue(RetryPolicy.safeToRepeat(method: "HEAD", keyed: false, sent: true))
        XCTAssertTrue(RetryPolicy.safeToRepeat(method: "POST", keyed: true, sent: true))
        XCTAssertTrue(RetryPolicy.safeToRepeat(method: "POST", keyed: false, sent: false))
        XCTAssertFalse(RetryPolicy.safeToRepeat(method: "POST", keyed: false, sent: true))
    }
}
