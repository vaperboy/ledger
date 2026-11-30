import SwiftUI

/// The part of the day the Home ground is tinted for; the phase drives only the two ground glows and one overlay.
enum MBDayPhase: CaseIterable {
    case morning, day, evening, night, dawn

    /// Glow at the top centre of the ground.
    var topGlow: Color {
        switch self {
        case .morning: return Color(hex: 0xF2C9A0, opacity: 0.18)
        case .day: return Color(hex: 0xD6B889, opacity: 0.16)
        case .evening: return Color(hex: 0xE0A070, opacity: 0.14)
        case .night: return Color(hex: 0x6F7FA8, opacity: 0.10)
        case .dawn: return Color(hex: 0xF6D2A8, opacity: 0.24)
        }
    }

    /// Glow low on the ground; none at night.
    var bottomGlow: Color? {
        switch self {
        case .morning: return Color(hex: 0xD6B889, opacity: 0.10)
        case .day: return Color(hex: 0xD6B889, opacity: 0.10)
        case .evening: return Color(hex: 0xB8935C, opacity: 0.08)
        case .night: return nil
        case .dawn: return Color(hex: 0xD6B889, opacity: 0.12)
        }
    }

    /// Dim over the Home grid.
    var overlay: Color? { self == .night ? MB.scrimNight : nil }

    /// Cross-fade used when the phase changes from `old` to this one.
    func fade(from old: MBDayPhase) -> Animation {
        if self == .night { return .easeInOut(duration: 0.25) }
        if old == .night && self == .dawn { return .easeInOut(duration: 0.35) }
        return .easeInOut(duration: 2.0)
    }
}
