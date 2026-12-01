import XCTest
import OnlineLogic

final class OnlineLogicFramesTests: XCTestCase {
    private func roundTrip(_ f: PhoenixFrame) throws -> PhoenixFrame {
        try JSONDecoder().decode(PhoenixFrame.self, from: JSONEncoder().encode(f))
    }

    func testJoin() throws {
        let f = RealtimeFrames.join(topic: "realtime:feed", filterTopics: ["a", "b"], accessToken: "tok", ref: 1)
        XCTAssertEqual(f.event, "phx_join")
        XCTAssertEqual(f.payload["config"]?["postgres_changes"], .array([.object([
            "event": .string("INSERT"), "schema": .string("public"), "table": .string("live_feed"), "filter": .string("topic=in.(a,b)")
        ])]))
        XCTAssertEqual(f.payload["access_token"]?.stringValue, "tok")
        XCTAssertEqual(try roundTrip(f), f)
    }

    func testPairIsPrivate() {
        let f = RealtimeFrames.joinPair(topic: "realtime:pair", accessToken: "t", ref: 2)
        XCTAssertEqual(f.payload["config"]?["private"], .bool(true))
        XCTAssertNil(f.payload["config"]?["postgres_changes"])
    }

    func testHeartbeatAndOthers() {
        let h = RealtimeFrames.heartbeat(ref: 3)
        XCTAssertEqual(h.topic, "phoenix")
        XCTAssertEqual(h.event, "heartbeat")
        XCTAssertEqual(RealtimeFrames.accessToken(topic: "t", token: "x", ref: 4).event, "access_token")
        XCTAssertEqual(RealtimeFrames.leave(topic: "t", ref: 5).event, "phx_leave")
    }

    func testChangeRecord() throws {
        let json = #"{"topic":"realtime:feed","event":"postgres_changes","payload":{"data":{"record":{"id":7,"topic":"auctions","kind":"bid","ref":"a1"}}},"ref":null}"#
        XCTAssertEqual(RealtimeFrames.decode(Data(json.utf8)), .change(LiveRow(id: 7, topic: "auctions", kind: "bid", ref: "a1")))
    }

    func testReplies() {
        let ok = #"{"topic":"t","event":"phx_reply","payload":{"status":"ok","response":{}},"ref":"1"}"#
        let bad = #"{"topic":"t","event":"phx_reply","payload":{"status":"error","response":{"reason":"nope"}},"ref":"2"}"#
        XCTAssertEqual(RealtimeFrames.decode(Data(ok.utf8)), .ok("1"))
        XCTAssertEqual(RealtimeFrames.decode(Data(bad.utf8)), .error("2", "nope"))
        XCTAssertEqual(RealtimeFrames.decode(Data("junk".utf8)), .other)
    }

    func testTyping() throws {
        let f = RealtimeFrames.typing(topic: "t", from: "me", ref: 9)
        XCTAssertEqual(f.event, "broadcast")
        let data = try JSONEncoder().encode(f)
        XCTAssertEqual(RealtimeFrames.decode(data), .typing(from: "me"))
    }
}
