import SwiftUI

enum OwnerPalette {
    static let others: [Color] = [Color(hex: 0x5B8DEF), Color(hex: 0x2FBF8F), Color(hex: 0xB57BEE), Color(hex: 0xEF7E6B), Color(hex: 0x8C97A8)]
}

enum TradeTint {
    static let ink = Color(hex: 0x1B1A22)
    static let soft = Color(hex: 0x4A4852)
    static let gain = Color(hex: 0x0E6A3C)
    static let loss = Color(hex: 0xA3201A)

    @MainActor static func of(_ tradeID: String, hue: String = "") -> Color { tone(tradeID, hue: hue).color }

    @MainActor static func tone(_ tradeID: String, hue: String = "") -> LookRGB {
        let base: UInt32 = EmblemCatalog.families[hue]?.top ?? EmblemCatalog.trade(tradeID)?.top ?? 0x8A93A0
        return pale(base)
    }

    static func pale(_ hex: UInt32) -> LookRGB { LookRGB(0xFFFFFF).over(LookRGB(hex), alpha: 0.74) }
}
