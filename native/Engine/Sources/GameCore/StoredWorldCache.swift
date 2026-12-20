import Foundation

public protocol IncrementallyStored {
    func incrementalJSON(previous: Any, previousJSON: JSONValue) -> JSONValue?
}

public final class StoredWorldCache: @unchecked Sendable {
    private struct Entry {
        var json: JSONValue
        var value: Any
        var written: Bool
    }

    private let lock = NSLock()
    private var entries: [String: Entry] = [:]

    public init() {}

    fileprivate func entry<T>(_ key: String, matching json: JSONValue, as type: T.Type) -> (value: T, written: Bool)? {
        lock.lock()
        defer { lock.unlock() }
        guard let e = entries[key], e.json == json, let v = e.value as? T else { return nil }
        return (v, e.written)
    }

    fileprivate func drop(_ key: String) {
        lock.lock()
        entries[key] = nil
        lock.unlock()
    }

    fileprivate func keep<T>(_ key: String, json: JSONValue, value: T, written: Bool) {
        lock.lock()
        entries[key] = Entry(json: json, value: value, written: written)
        lock.unlock()
    }
}

extension GameState {
    public func storedWorld<T: Codable & Equatable & Sendable>(_ key: String, _ type: T.Type = T.self) -> T? {
        guard let json = rest[key] else { return nil }
        if let hit = transient.worlds.entry(key, matching: json, as: T.self) { return hit.value }
        guard let value = json.decoded(as: T.self) else { return nil }
        transient.worlds.keep(key, json: json, value: value, written: false)
        return value
    }

    public mutating func storeWorld<T: Codable & Equatable & Sendable>(_ key: String, _ value: T) {
        var reused: JSONValue?
        if let current = rest[key], let hit = transient.worlds.entry(key, matching: current, as: T.self), hit.written {
            if hit.value == value { return }
            if let incremental = value as? IncrementallyStored { reused = incremental.incrementalJSON(previous: hit.value, previousJSON: current) }
        }
        let json = reused ?? JSONValue(encoding: value)
        rest[key] = json
        if json.isNull || json.needsCleaning {
            transient.worlds.drop(key)
        } else {
            transient.worlds.keep(key, json: json, value: value, written: true)
        }
    }
}
