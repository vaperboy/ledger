import Foundation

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
        if let json = rest[key], let hit = transient.worlds.entry(key, matching: json, as: T.self), hit.written, hit.value == value { return }
        let json = JSONValue(encoding: value)
        rest[key] = json
        transient.worlds.keep(key, json: json, value: value, written: true)
    }
}
