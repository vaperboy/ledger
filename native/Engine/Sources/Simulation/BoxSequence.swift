import Foundation

public enum BoxClimb {
    public static func steps(to real: BoxRarity) -> [BoxRarity] {
        BoxRarity.allCases.filter { $0 <= real }
    }

    public static func duration(to real: BoxRarity, step: Double) -> Double {
        Double(steps(to: real).count) * step
    }

    public static func shown(at elapsed: Double, to real: BoxRarity, step: Double) -> BoxRarity {
        let list: [BoxRarity] = steps(to: real)
        guard step > 0, elapsed > 0 else { return list[0] }
        let index: Int = min(list.count - 1, Int(elapsed / step))
        return list[index]
    }
}

public struct BoxQueue: Equatable, Sendable {
    public struct Lot: Equatable, Sendable {
        public var kind: BoxKind
        public var count: Int

        public init(kind: BoxKind, count: Int) {
            self.kind = kind
            self.count = count
        }
    }

    public private(set) var lots: [Lot]
    public let total: Int

    public init(lots: [Lot]) {
        let kept: [Lot] = lots.filter { $0.count > 0 }
        self.lots = kept
        total = kept.reduce(0) { $0 + $1.count }
    }

    public init(kind: BoxKind, count: Int) {
        self.init(lots: [Lot(kind: kind, count: count)])
    }

    public init(stock: [String: Int], allowed: (BoxKind) -> Bool) {
        let counts: [String: Int] = BoxKind.currentStock(stock)
        self.init(lots: BoxKind.allCases.compactMap { (kind: BoxKind) -> Lot? in
            let n: Int = counts[kind.rawValue] ?? 0
            return n > 0 && allowed(kind) ? Lot(kind: kind, count: n) : nil
        })
    }

    public var remaining: Int { lots.reduce(0) { $0 + $1.count } }
    public var opened: Int { total - remaining }
    public var isEmpty: Bool { lots.isEmpty }
    public var current: BoxKind? { lots.first?.kind }

    public func batch(limit: Int) -> Lot? {
        guard let first = lots.first else { return nil }
        return Lot(kind: first.kind, count: min(max(1, limit), first.count))
    }

    public mutating func advance(by n: Int) {
        var left: Int = max(0, n)
        while left > 0, !lots.isEmpty {
            let take: Int = min(left, lots[0].count)
            lots[0].count -= take
            left -= take
            if lots[0].count == 0 { lots.removeFirst() }
        }
    }

    public var signature: String {
        lots.map { "\($0.kind.rawValue)x\($0.count)" }.joined(separator: ".")
    }
}
