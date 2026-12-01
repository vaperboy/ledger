import Foundation

public struct Overlay: Equatable, Identifiable, Sendable {
    public enum Kind: Equatable, Sendable {
        case figure(delta: Double), mark(String), insert, remove, hold(Double)
    }

    public var id: String
    public var scope: String
    public var kind: Kind
    public var startedAt: Double

    public init(id: String, scope: String, kind: Kind, startedAt: Double) {
        self.id = id
        self.scope = scope
        self.kind = kind
        self.startedAt = startedAt
    }
}

public struct RollbackNote: Equatable, Sendable {
    public var scope: String
    public var reason: String
    public var id: String

    public init(scope: String, reason: String, id: String) {
        self.scope = scope
        self.reason = reason
        self.id = id
    }
}

public struct OverlayLedger: Equatable, Sendable {
    public private(set) var all: [Overlay]

    public init() {
        all = []
    }

    public mutating func begin(_ o: Overlay) {
        guard !all.contains(where: { $0.id == o.id }) else { return }
        all.append(o)
    }

    public mutating func confirm(_ id: String) {
        all.removeAll { $0.id == id }
    }

    public mutating func rollBack(_ id: String, reason: String) -> RollbackNote? {
        guard let index = all.firstIndex(where: { $0.id == id }) else { return nil }
        let o = all.remove(at: index)
        return RollbackNote(scope: o.scope, reason: reason, id: o.id)
    }

    public func overlays(scope: String) -> [Overlay] {
        all.filter { $0.scope == scope }
    }

    public func figureDelta(scope: String) -> Double {
        overlays(scope: scope).reduce(0) { total, o in
            if case .figure(let d) = o.kind { return total + d }
            return total
        }
    }

    public func isPending(scope: String) -> Bool {
        all.contains { $0.scope == scope }
    }

    public mutating func stale(now: Double, olderThan: Double) -> [Overlay] {
        let old = all.filter { now - $0.startedAt > olderThan }
        all.removeAll { now - $0.startedAt > olderThan }
        return old
    }
}
