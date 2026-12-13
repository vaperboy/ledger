import SwiftUI
import Simulation

extension MB {
    static let shadowInk = Color.black
    static let glint = Color.white
    static let badgeTeal = Color(hex: 0x6FC3B8)
    static let foundingTitleTop = Color(hex: 0xFFFDF7)
    static let foundingTitleBottom = Color(hex: 0xEBDCBC)
    static let foundingNameTop = Color(hex: 0xFFFFFF)
    static let foundingNameBottom = Color(hex: 0xF1E3C3)
    static let foundingSpark = Color(hex: 0xFFF8E4)

    static func swatch(_ hex: UInt32) -> Color { Color(hex: hex) }
}

enum MBAvatarPalette {
    static let skinFallback: UInt32 = 0xE0B48E
    static let backdrop = Color(hex: 0x2A2C30)
    static let line = Color(hex: 0x1E1B1A)
    static let lip = Color(hex: 0x8A4A44)
    static let collar = Color(hex: 0xF1EBDD)
}

enum ProfileAvatar {
    static let colours: [Color] = [Color(hex: 0xD6B889), Color(hex: 0x86B4A0), Color(hex: 0x7F9BC4), Color(hex: 0xC48CB8),
                                   Color(hex: 0xCF9A6A), Color(hex: 0xA8B88A), Color(hex: 0xC8706A), Color(hex: 0x9A94C4)]
}

extension BoxKind {
    var drawingColors: [Color] {
        switch self {
        case .free: return [Color(hex: 0x7FC79B), Color(hex: 0x2F5A44)]
        case .cabinet: return [Color(hex: 0xD6B889), Color(hex: 0x7A5A2E)]
        case .grand: return [Color(hex: 0xB59AD6), Color(hex: 0x4B3470)]
        case .cardBasic: return [Color(hex: 0x8FB4C9), Color(hex: 0x2E4A5C)]
        case .cardPremium: return [Color(hex: 0xC9A0D6), Color(hex: 0x4A2E5C)]
        case .cardElite: return [Color(hex: 0xE6C463), Color(hex: 0x6B4E12)]
        case .elite: return [Color(hex: 0xF0CF6A), Color(hex: 0x3A2A08)]
        case .eventBasic, .eventPremium, .eventElite:
            let c: [UInt32] = EventBoxes.box(self)?.colors ?? []
            return [Color(hex: c.first ?? 0xE5577A), Color(hex: c.count > 1 ? c[1] : 0x3A0F1E)]
        default:
            let c: [UInt32] = themed?.colors ?? []
            return [Color(hex: c.first ?? 0xD6B889), Color(hex: c.count > 1 ? c[1] : 0x3A2A08)]
        }
    }
}
