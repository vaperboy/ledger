import Foundation
import Observation

enum RequestKey {
    static func make() -> String { UUID().uuidString }
}

struct WriteSpec {
    var op: String
    var args: [String: Any]
    var label: String
    var scope: String
    var needsLiveLink: Bool
    var once: Bool = false
    var expiresAt: Date?
}

final class WriteBox<T>: @unchecked Sendable {
    var value: T?
}

enum WriteResult {
    case done(replayed: Bool)
    case rolledBack(String)
    case pending(key: String)
}

@MainActor @Observable
final class OverlayLedger {
    static let shared = OverlayLedger()

    private(set) var keys: [String: String] = [:]
    private(set) var settled: Set<String> = []

    func begin(scope: String, key: String) {
        keys[scope] = key
        settled.remove(scope)
    }

    func confirm(scope: String) {
        if keys[scope] != nil { settled.insert(scope) }
    }

    func rollBack(scope: String) {
        keys[scope] = nil
        settled.remove(scope)
    }

    func key(for scope: String) -> String? { keys[scope] }

    func isPending(_ scope: String) -> Bool { keys[scope] != nil && !settled.contains(scope) }

    func isKept(_ scope: String) -> Bool { keys[scope] != nil }
}

@MainActor
final class OnlineActions {
    static let shared = OnlineActions()

    func perform(_ spec: WriteSpec, apply: (() -> Void)? = nil, undo: (() -> Void)? = nil, send: (String) async throws -> Bool) async -> WriteResult {
        let ledger = OverlayLedger.shared
        if let held = ledger.key(for: spec.scope), ledger.isPending(spec.scope) || spec.once {
            return ledger.isPending(spec.scope) ? .pending(key: held) : .done(replayed: true)
        }
        let key: String = RequestKey.make()
        ledger.begin(scope: spec.scope, key: key)
        apply?()
        do {
            let replayed: Bool = try await send(key)
            ledger.confirm(scope: spec.scope)
            return .done(replayed: replayed)
        } catch {
            undo?()
            ledger.rollBack(scope: spec.scope)
            return .rolledBack(OnlineWords.friendly(error))
        }
    }
}

extension SupabaseOnlineService {
    func runOnce(key: String, op: String, args: [String: Any], device: String) async throws -> Bool {
        let data: Data = try await rpcData("run_once", ["p_request": key, "p_op": op, "p_args": args, "p_device": device])
        let object: Any? = try? JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed])
        return (object as? [String: Any])?["replayed"] as? Bool ?? false
    }
}
