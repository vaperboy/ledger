import Foundation

public struct StorefrontRule: Codable, Equatable, Sendable, Identifiable {
    public var storefront: String
    public var paidBoxes: Bool
    public var lookTrade: Bool

    public var id: String { storefront }

    public init(storefront: String, paidBoxes: Bool, lookTrade: Bool) {
        self.storefront = storefront
        self.paidBoxes = paidBoxes
        self.lookTrade = lookTrade
    }
}

public enum StorefrontRules {
    public static let bundled: [StorefrontRule] = [
        StorefrontRule(storefront: "BEL", paidBoxes: false, lookTrade: false),
        StorefrontRule(storefront: "NLD", paidBoxes: false, lookTrade: false),
    ]

    public static func rule(_ storefront: String?, in rules: [StorefrontRule] = bundled) -> StorefrontRule {
        let code: String = (storefront ?? "").uppercased()
        return rules.first { (r: StorefrontRule) -> Bool in r.storefront == code }
            ?? StorefrontRule(storefront: code, paidBoxes: true, lookTrade: true)
    }
}
