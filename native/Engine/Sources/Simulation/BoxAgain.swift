import Foundation

public enum BoxAgain: Equatable, Sendable {
    case none
    case fromStock(count: Int, left: Int)
    case forGold(count: Int, cost: Int)
    case needsGold(count: Int, cost: Int)

    public static func offer(count asked: Int, stock: Int, gold: Int, price: Int) -> BoxAgain {
        let held: Int = max(0, stock)
        let wanted: Int = max(1, asked)
        guard price > 0 else {
            let n: Int = min(wanted, held)
            return n > 0 ? .fromStock(count: n, left: held) : .none
        }
        if held >= wanted { return .fromStock(count: wanted, left: held) }
        let cost: Int = (wanted - held) * price
        return cost <= max(0, gold) ? .forGold(count: wanted, cost: cost) : .needsGold(count: wanted, cost: cost)
    }

    public static func next(after count: Int, stock: Int, gold: Int, price: Int) -> BoxAgain {
        let same: BoxAgain = offer(count: count, stock: stock, gold: gold, price: price)
        guard !same.canOpen, count > 1 else { return same }
        let one: BoxAgain = offer(count: 1, stock: stock, gold: gold, price: price)
        return one.canOpen ? one : same
    }

    public var count: Int {
        switch self {
        case .none: return 0
        case .fromStock(let n, _), .forGold(let n, _), .needsGold(let n, _): return n
        }
    }

    public var canOpen: Bool {
        switch self {
        case .fromStock, .forGold: return true
        case .none, .needsGold: return false
        }
    }

    public var cost: Int {
        switch self {
        case .forGold(_, let c), .needsGold(_, let c): return c
        case .none, .fromStock: return 0
        }
    }
}
