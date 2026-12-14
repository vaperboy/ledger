import Foundation
import CryptoKit
import DeviceCheck

protocol DeviceAttesting: Sendable {
    var isSupported: Bool { get }
    func generateKey() async throws -> String
    func attestKey(_ keyID: String, clientDataHash: Data) async throws -> Data
    func generateAssertion(_ keyID: String, clientDataHash: Data) async throws -> Data
}

struct SystemDeviceAttesting: DeviceAttesting {
    var isSupported: Bool { DCAppAttestService.shared.isSupported }
    func generateKey() async throws -> String { try await DCAppAttestService.shared.generateKey() }
    func attestKey(_ keyID: String, clientDataHash: Data) async throws -> Data {
        try await DCAppAttestService.shared.attestKey(keyID, clientDataHash: clientDataHash)
    }
    func generateAssertion(_ keyID: String, clientDataHash: Data) async throws -> Data {
        try await DCAppAttestService.shared.generateAssertion(keyID, clientDataHash: clientDataHash)
    }
}

struct AttestReply: Sendable {
    var status: Int
    var body: Data

    var message: String {
        ((try? JSONSerialization.jsonObject(with: body)) as? [String: Any])?["message"] as? String ?? ""
    }

    var attestedUntil: Date? {
        guard let seconds = ((try? JSONSerialization.jsonObject(with: body)) as? [String: Any])?["attestedUntil"] as? Double else { return nil }
        return Date(timeIntervalSince1970: seconds)
    }

    var challenge: String? {
        ((try? JSONSerialization.jsonObject(with: body)) as? [String: Any])?["challenge"] as? String
    }
}

typealias AttestCall = @Sendable ([String: String]) async throws -> AttestReply

actor AppAttestClient {
    static let renewMargin: TimeInterval = 120

    private let device: any DeviceAttesting
    private let defaults: UserDefaults
    private let clock: @Sendable () -> Date
    private var validUntil: [String: Date] = [:]
    private var running: Task<Date, Error>?

    private static let keyName = "ledger.attest.keyID"
    private static let registeredName = "ledger.attest.registered"

    init(device: any DeviceAttesting = SystemDeviceAttesting(), defaults: UserDefaults = .standard, clock: @escaping @Sendable () -> Date = { Date() }) {
        self.device = device
        self.defaults = defaults
        self.clock = clock
    }

    var isSupported: Bool { device.isSupported }

    func isFresh(userID: String) -> Bool {
        guard let until = validUntil[userID] else { return false }
        return until.timeIntervalSince(clock()) > Self.renewMargin
    }

    @discardableResult
    func renew(userID: String, call: @escaping AttestCall) async throws -> Date {
        if let running { return try await running.value }
        guard device.isSupported else { throw OnlineError.deviceNotVerified }
        let task = Task { try await self.attest(userID: userID, call: call) }
        running = task
        defer { running = nil }
        let until: Date = try await task.value
        validUntil[userID] = until
        return until
    }

    func forget() {
        validUntil = [:]
    }

    private var storedKey: String? {
        get { defaults.string(forKey: Self.keyName) }
        set { defaults.set(newValue, forKey: Self.keyName) }
    }

    private func isRegistered(_ keyID: String, userID: String) -> Bool {
        (defaults.stringArray(forKey: Self.registeredName) ?? []).contains(keyID + ":" + userID)
    }

    private func markRegistered(_ keyID: String, userID: String) {
        var all: [String] = defaults.stringArray(forKey: Self.registeredName) ?? []
        let entry: String = keyID + ":" + userID
        if !all.contains(entry) { all.append(entry) }
        defaults.set(all, forKey: Self.registeredName)
    }

    private func clearKey() {
        defaults.removeObject(forKey: Self.keyName)
    }

    private func attest(userID: String, call: AttestCall) async throws -> Date {
        let keyID: String
        if let existing = storedKey { keyID = existing } else {
            keyID = try await device.generateKey()
            storedKey = keyID
        }
        if isRegistered(keyID, userID: userID) {
            let reply: AttestReply = try await assert(keyID: keyID, userID: userID, call: call)
            if let until = reply.attestedUntil { return until }
            if reply.message == "attest_unknown_key" || reply.message == "attest_replay" { return try await register(keyID: keyID, userID: userID, call: call, retried: false) }
            throw failure(reply)
        }
        return try await register(keyID: keyID, userID: userID, call: call, retried: false)
    }

    private func challenge(purpose: String, call: AttestCall) async throws -> String {
        let reply: AttestReply = try await call(["action": "challenge", "purpose": purpose])
        guard let value = reply.challenge else { throw failure(reply) }
        return value
    }

    private func clientDataHash(challenge: String, userID: String) -> Data {
        Data(SHA256.hash(data: Data((challenge + "|" + userID).utf8)))
    }

    private func assert(keyID: String, userID: String, call: AttestCall) async throws -> AttestReply {
        let value: String = try await challenge(purpose: "assert", call: call)
        let assertion: Data
        do {
            assertion = try await device.generateAssertion(keyID, clientDataHash: clientDataHash(challenge: value, userID: userID))
        } catch {
            throw OnlineError.deviceNotVerified
        }
        return try await call(["action": "assert", "keyId": keyID, "challenge": value, "assertion": assertion.base64EncodedString()])
    }

    private func register(keyID: String, userID: String, call: AttestCall, retried: Bool) async throws -> Date {
        let value: String = try await challenge(purpose: "register", call: call)
        let attestation: Data
        do {
            attestation = try await device.attestKey(keyID, clientDataHash: clientDataHash(challenge: value, userID: userID))
        } catch {
            guard !retried else { throw OnlineError.deviceNotVerified }
            clearKey()
            let fresh: String = try await device.generateKey()
            storedKey = fresh
            return try await register(keyID: fresh, userID: userID, call: call, retried: true)
        }
        let reply: AttestReply = try await call(["action": "register", "keyId": keyID, "challenge": value, "attestation": attestation.base64EncodedString()])
        if let until = reply.attestedUntil {
            markRegistered(keyID, userID: userID)
            return until
        }
        if reply.message == "attest_known" {
            markRegistered(keyID, userID: userID)
            let again: AttestReply = try await assert(keyID: keyID, userID: userID, call: call)
            if let until = again.attestedUntil { return until }
            throw failure(again)
        }
        throw failure(reply)
    }

    private func failure(_ reply: AttestReply) -> OnlineError {
        SupabaseWire.mapError(status: reply.status, body: reply.body)
    }
}
