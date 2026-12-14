import XCTest
@testable import Ledger

private final class ScriptedDevice: DeviceAttesting, @unchecked Sendable {
    private let lock = NSLock()
    private(set) var generated = 0
    private(set) var attested = 0
    private(set) var asserted = 0
    let isSupported: Bool

    init(isSupported: Bool = true) { self.isSupported = isSupported }

    func generateKey() async throws -> String { lock.withLock { generated += 1; return "key-\(generated)" } }
    func attestKey(_ keyID: String, clientDataHash: Data) async throws -> Data { lock.withLock { attested += 1 }; return Data([1, 2, 3]) }
    func generateAssertion(_ keyID: String, clientDataHash: Data) async throws -> Data { lock.withLock { asserted += 1 }; return Data([4, 5, 6]) }
}

private final class ScriptedServer: @unchecked Sendable {
    private let lock = NSLock()
    private(set) var actions: [String] = []
    var registerReply: String
    var assertReply: String

    init(registerReply: String = "{\"attestedUntil\":4102444800}", assertReply: String = "{\"attestedUntil\":4102444800}") {
        self.registerReply = registerReply
        self.assertReply = assertReply
    }

    var call: AttestCall {
        { [self] (fields: [String: String]) -> AttestReply in
            let action: String = fields["action"] ?? ""
            lock.withLock { actions.append(action) }
            switch action {
            case "challenge": return AttestReply(status: 200, body: Data("{\"challenge\":\"abc\"}".utf8))
            case "register": return AttestReply(status: registerReply.contains("attestedUntil") ? 200 : 400, body: Data(registerReply.utf8))
            default: return AttestReply(status: assertReply.contains("attestedUntil") ? 200 : 400, body: Data(assertReply.utf8))
            }
        }
    }
}

final class AppAttestClientTests: XCTestCase {
    private func defaults() -> UserDefaults {
        let name: String = "attest-tests-" + UUID().uuidString
        let d = UserDefaults(suiteName: name) ?? .standard
        d.removePersistentDomain(forName: name)
        return d
    }

    func testFirstRenewMakesAKeyAndRegistersIt() async throws {
        let device = ScriptedDevice()
        let server = ScriptedServer()
        let client = AppAttestClient(device: device, defaults: defaults())
        _ = try await client.renew(userID: "u1", call: server.call)
        XCTAssertEqual(server.actions, ["challenge", "register"])
        XCTAssertEqual(device.generated, 1)
        XCTAssertEqual(device.attested, 1)
        let fresh: Bool = await client.isFresh(userID: "u1")
        XCTAssertTrue(fresh)
    }

    func testSecondRenewForTheSameAccountAsserts() async throws {
        let device = ScriptedDevice()
        let server = ScriptedServer()
        let client = AppAttestClient(device: device, defaults: defaults())
        _ = try await client.renew(userID: "u1", call: server.call)
        _ = try await client.renew(userID: "u1", call: server.call)
        XCTAssertEqual(server.actions, ["challenge", "register", "challenge", "assert"])
        XCTAssertEqual(device.generated, 1)
        XCTAssertEqual(device.asserted, 1)
    }

    func testAnotherAccountOnTheSameDeviceRegistersTheSameKey() async throws {
        let device = ScriptedDevice()
        let server = ScriptedServer()
        let client = AppAttestClient(device: device, defaults: defaults())
        _ = try await client.renew(userID: "u1", call: server.call)
        _ = try await client.renew(userID: "u2", call: server.call)
        XCTAssertEqual(device.generated, 1)
        XCTAssertEqual(device.attested, 2)
    }

    func testKnownKeyFallsBackToAssertion() async throws {
        let device = ScriptedDevice()
        let server = ScriptedServer(registerReply: "{\"message\":\"attest_known\"}")
        let client = AppAttestClient(device: device, defaults: defaults())
        _ = try await client.renew(userID: "u1", call: server.call)
        XCTAssertEqual(server.actions, ["challenge", "register", "challenge", "assert"])
    }

    func testUnsupportedDeviceIsRefused() async {
        let client = AppAttestClient(device: ScriptedDevice(isSupported: false), defaults: defaults())
        do {
            _ = try await client.renew(userID: "u1", call: ScriptedServer().call)
            XCTFail("renewed on an unsupported device")
        } catch {
            XCTAssertEqual(error as? OnlineError, .deviceNotVerified)
        }
    }

    func testServerRefusalIsReported() async {
        let server = ScriptedServer(registerReply: "{\"message\":\"attest_nonce\"}")
        let client = AppAttestClient(device: ScriptedDevice(), defaults: defaults())
        do {
            _ = try await client.renew(userID: "u1", call: server.call)
            XCTFail("accepted a refused attestation")
        } catch {
            XCTAssertEqual(error as? OnlineError, .deviceNotVerified)
        }
        let fresh: Bool = await client.isFresh(userID: "u1")
        XCTAssertFalse(fresh)
    }

    func testErrorMessagesMapToPlayerWords() {
        XCTAssertEqual(SupabaseWire.mapError(status: 400, body: Data("{\"message\":\"apple_required\"}".utf8)), .appleRequired)
        XCTAssertEqual(SupabaseWire.mapError(status: 400, body: Data("{\"message\":\"attest_required\"}".utf8)), .deviceNotVerified)
        XCTAssertEqual(SupabaseWire.mapError(status: 400, body: Data("{\"message\":\"attest_signature\"}".utf8)), .deviceNotVerified)
    }
}
