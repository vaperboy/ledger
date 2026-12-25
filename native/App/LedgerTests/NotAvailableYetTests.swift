import XCTest
import OnlineLogic
@testable import Ledger

final class NotAvailableYetTests: XCTestCase {
    private let line = "Not available yet. This switches on with the next server update."

    private func mapped(_ status: Int, _ body: String) -> OnlineError { SupabaseWire.mapError(status: status, body: Data(body.utf8)) }

    private func answer(_ status: Int, _ body: String) async -> OnlineError? {
        let (service, _) = FeedbackFixtures.service { _ in (Data(body.utf8), status) }
        do {
            _ = try await service.sponsorRoom(owner: "p1")
            return nil
        } catch {
            return error as? OnlineError
        }
    }

    func testAFunctionTheServerDoesNotHave() async {
        let body = #"{"code":"PGRST202","message":"Could not find the function public.sponsor_room(p_owner) in the schema cache"}"#
        let got = await answer(404, body)
        XCTAssertEqual(got, .notAvailable)
        XCTAssertEqual(got?.errorDescription, line)
        XCTAssertEqual(mapped(404, #"{"code":"NOT_FOUND","message":"Requested function was not found"}"#), .notAvailable)
        XCTAssertEqual(mapped(400, #"{"code":"P0001","message":"unknown_action"}"#), .notAvailable)
    }

    func testPermissionDenied() async {
        let body = #"{"code":"42501","message":"permission denied for function sponsor_room"}"#
        let got = await answer(403, body)
        XCTAssertEqual(got, .notAvailable)
        XCTAssertEqual(mapped(401, body), .notAvailable)
    }

    func testAnEmptyReply() async {
        for body in ["", "null"] {
            let got = await answer(200, body)
            XCTAssertEqual(got, .notAvailable, body)
        }
    }

    func testATimeout() async {
        let tokens = AuthFixtures.provider(store: MemorySessionStore(AuthFixtures.session()), transport: SilentTransport())
        let service = SupabaseOnlineService(baseURL: AuthFixtures.base, apiKey: "key", tokens: tokens, transport: SilentTransport())
        do {
            _ = try await service.sponsorRoom(owner: "p1")
            XCTFail("expected a timeout")
        } catch {
            XCTAssertEqual(error as? OnlineError, .timedOut)
            XCTAssertEqual(OnlineWords.friendly(error), ConflictVoiceLine.timedOut)
        }
    }

    func testARealRefusalIsStillARefusal() {
        XCTAssertEqual(mapped(400, #"{"code":"P0001","message":"not_found"}"#), .notFound)
        XCTAssertEqual(mapped(403, #"{"code":"42501","message":"new row violates row-level security policy for table \"blocks\""}"#),
                       .rejected(ConflictVoiceLine.generic(#"new row violates row-level security policy for table "blocks""#)))
    }
}

private struct SilentTransport: HTTPTransport {
    func send(_ request: URLRequest) async throws -> (Data, Int) { throw OnlineError.timedOut }
}

private enum ConflictVoiceLine {
    static var timedOut: String { ConflictVoice.transport(.timedOut).text }
    static func generic(_ key: String) -> String { ConflictVoice.voice(serverKey: key, amount: "", context: .none).text }
}
