import Foundation

public enum BoxStock {
    public static func adding(_ kinds: [BoxKind], to stock: [String: Int]) -> [String: Int] {
        var out: [String: Int] = stock
        for kind in kinds { out[kind.rawValue, default: 0] += 1 }
        return out
    }
}
