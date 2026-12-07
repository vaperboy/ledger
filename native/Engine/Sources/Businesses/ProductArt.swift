import Foundation
import GameCore

public enum ProductArt {
    public static func slug(_ name: String) -> String {
        var out = ""
        var gap = false
        for scalar in name.lowercased().unicodeScalars where scalar != "'" && scalar != "\u{2019}" {
            let isWord = (scalar >= "a" && scalar <= "z") || (scalar >= "0" && scalar <= "9")
            if isWord {
                if gap && !out.isEmpty { out.append("_") }
                out.unicodeScalars.append(scalar)
                gap = false
            } else {
                gap = true
            }
        }
        return out
    }

    public static func unbranded(_ name: String, brand: String) -> String {
        guard !brand.isEmpty, name.count > brand.count, name.lowercased().hasPrefix(brand.lowercased() + " ") else { return name }
        return String(name.dropFirst(brand.count + 1))
    }

    public static func keys(tradeID: String, name: String, brand: String) -> [String] {
        let key = slug(unbranded(name, brand: brand))
        return key.isEmpty ? [] : [tradeID + "." + key, key]
    }

    public static func keys(_ co: Company, name: String) -> [String] {
        keys(tradeID: co.type, name: name, brand: SalesItems.shortName(co))
    }

    public static func defaultNouns(tradeID: String, family: String) -> [String] {
        (SalesItems.tradeNouns[tradeID] ?? SalesItems.familyNouns[family] ?? [("standard", 1, 1)]).map(\.0)
    }
}
