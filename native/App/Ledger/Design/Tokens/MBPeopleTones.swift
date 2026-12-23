import SwiftUI

enum ProfileTone: CaseIterable {
    case amber, pink, plum

    var fill: Color {
        switch self {
        case .amber: return Color(hex: 0xFFC46B)
        case .pink: return Color(hex: 0xF4A9C4)
        case .plum: return Color(hex: 0x46336E)
        }
    }

    var ink: Color {
        switch self {
        case .amber: return Color(hex: 0x3A2200)
        case .pink: return Color(hex: 0x4A0F2A)
        case .plum: return Color(hex: 0xFFFFFF)
        }
    }
}

extension MBIcon {
    var senderFill: Color {
        switch self {
        case .bank, .document: return Color(hex: 0x0E1B33)
        case .team: return Color(hex: 0x6D3FB0)
        case .home: return Color(hex: 0x1F5BD8)
        case .chartUp: return Color(hex: 0xA8430A)
        case .person: return Color(hex: 0x1E6B45)
        case .trophy: return Color(hex: 0x946D00)
        case .warning: return Color(hex: 0xB3261E)
        default: return Color(hex: 0x55555C)
        }
    }
}
