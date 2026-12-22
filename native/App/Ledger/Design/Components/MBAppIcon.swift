import SwiftUI

extension PhoneApp {
    var mbIcon: MBIcon {
        switch self {
        case .bank: return .bank
        case .atlas: return .shield
        case .market: return .chartUp
        case .luxury: return .diamond
        case .marketplace: return .cart
        case .airStay: return .bed
        case .rankings: return .crown
        case .inbox: return .inbox
        case .desk: return .calendar
        case .profile: return .person
        case .goals: return .star
        case .settings: return .settings
        case .admin: return .lockedScreen
        }
    }
}

struct MBIconTile: View {
    let icon: MBIcon
    let accent: MBAccent
    var size: CGFloat = 60

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: size * 0.233, style: .continuous)
        ZStack {
            Color.clear
                .frame(width: size, height: size)
                .mbGlass(shape, tint: accent.color.opacity(0.14))
            shape.strokeBorder(MB.cardEdge, lineWidth: MB.Stroke.hair)
            shape
                .strokeBorder(LinearGradient(colors: [MB.cardTopLight, .clear], startPoint: .topLeading, endPoint: .center), lineWidth: MB.Stroke.hair)
                .padding(MB.Stroke.hair)
            MBIconView(icon, size: size * 0.43, color: accent.glyph)
        }
        .frame(width: size, height: size)
    }
}
