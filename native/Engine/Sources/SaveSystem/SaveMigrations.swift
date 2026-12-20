import Foundation
import GameCore

public struct SaveMigration: Sendable {
    public let name: String
    public let apply: @Sendable ([String: JSONValue]) -> [String: JSONValue]

    public init(_ name: String, _ apply: @escaping @Sendable ([String: JSONValue]) -> [String: JSONValue]) {
        self.name = name
        self.apply = apply
    }
}

public enum SaveMigrations {
    public static let steps: [SaveMigration] = [
        SaveMigration("close-old-company-sales") { state in
            var s = state
            guard let listings = s[StateKey.saleListings]?.array else { return s }
            var closed: [JSONValue] = []
            let names = Dictionary(uniqueKeysWithValues: (s["cos"]?.array ?? []).compactMap { c -> (Int, String)? in c["id"].isNull ? nil : (c["id"].int, c["name"].string) })
            for l in listings where !l["co"].isNull {
                closed.append(.object(["co": .number(Double(l["co"].int)), "name": .string(names[l["co"].int] ?? "your company")]))
            }
            s[StateKey.saleListings] = nil
            if !closed.isEmpty { s[StateKey.closedSaleListings] = .array((s[StateKey.closedSaleListings]?.array ?? []) + closed) }
            return s
        },
    ]
}
