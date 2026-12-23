import SwiftUI

enum OwnerPalette {
    static let others: [Color] = [Color(hex: 0x5B8DEF), Color(hex: 0x2FBF8F), Color(hex: 0xB57BEE), Color(hex: 0xEF7E6B), Color(hex: 0x8C97A8)]
}

enum TradeTint {
    static let ink = Color(hex: 0x1B1A22)
    static let soft = Color(hex: 0x4A4852)

    static func pale(_ hex: UInt32) -> LookRGB { LookRGB(0xFFFFFF).over(LookRGB(hex), alpha: 0.74) }
}
