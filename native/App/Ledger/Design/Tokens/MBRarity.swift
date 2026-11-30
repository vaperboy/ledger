import SwiftUI
import Simulation

/// The four rarities and their colours; the one place rarity colour lives.
enum MBRarity: Int, Comparable, CaseIterable {
    case common, rare, epic, legendary

    static func < (a: MBRarity, b: MBRarity) -> Bool { a.rawValue < b.rawValue }

    init(_ box: BoxRarity) {
        switch box {
        case .common: self = .common
        case .rare: self = .rare
        case .epic: self = .epic
        case .legendary: self = .legendary
        }
    }

    init(_ frame: EmblemFrame) {
        switch frame {
        case .plain, .common: self = .common
        case .rare: self = .rare
        case .epic: self = .epic
        case .legendary: self = .legendary
        }
    }

    /// Used everywhere outside the Store.
    var color: Color {
        switch self {
        case .common: return Color(hex: 0xB9B4A8)
        case .rare: return Color(hex: 0x6FA8E8)
        case .epic: return Color(hex: 0xB58CF0)
        case .legendary: return Color(hex: 0xFFA94D)
        }
    }

    /// Higher-chroma variant for the Store and the box opening only.
    var vivid: Color {
        switch self {
        case .common: return Color(hex: 0xD3DAE2)
        case .rare: return Color(hex: 0x3E8BFF)
        case .epic: return Color(hex: 0xA855FF)
        case .legendary: return Color(hex: 0xFF8A1F)
        }
    }

    /// Text on a fill of `color` or `vivid`.
    var ink: Color {
        switch self {
        case .common: return Color(hex: 0x15130F)
        case .rare: return Color(hex: 0x061426)
        case .epic: return Color(hex: 0x150A26)
        case .legendary: return Color(hex: 0x2A1400)
        }
    }

    var glowOpacity: Double {
        switch self {
        case .common: return 0
        case .rare: return 0.35
        case .epic: return 0.40
        case .legendary: return 0.50
        }
    }

    var glowRadius: CGFloat {
        switch self {
        case .common: return 0
        case .rare: return 8
        case .epic: return 10
        case .legendary: return 14
        }
    }

    /// Edge stroke width; the step carries rarity without relying on hue.
    var edgeWidth: CGFloat {
        switch self {
        case .common: return 1
        case .rare: return 1.5
        case .epic, .legendary: return 2
        }
    }

    /// Spoken name for accessibility labels.
    var title: String {
        switch self {
        case .common: return "Common"
        case .rare: return "Rare"
        case .epic: return "Epic"
        case .legendary: return "Legendary"
        }
    }
}
