import SwiftUI

extension PhoneApp {
    var mbIcon: MBIcon {
        switch self {
        case .bank: return .bank
        case .stats: return .stats
        case .atlas: return .shield
        case .market: return .chartUp
        case .luxury: return .diamond
        case .marketplace: return .cart
        case .auctions: return .gavel
        case .airStay: return .bed
        case .techPro: return .laptop
        case .store: return .store
        case .competition: return .flag
        case .rankings: return .crown
        case .world: return .globe
        case .inbox: return .inbox
        case .news: return .newspaper
        case .desk: return .calendar
        case .profile: return .person
        case .season: return .star
        case .settings: return .settings
        case .admin: return .lockedScreen
        }
    }
}

extension MBAccent {
    var glyph: Color {
        let c = color.resolve(in: EnvironmentValues())
        return Color(.sRGBLinear, red: Double(c.linearRed) * 0.8 + 0.2, green: Double(c.linearGreen) * 0.8 + 0.2, blue: Double(c.linearBlue) * 0.8 + 0.2, opacity: Double(c.opacity))
    }
}

struct MBAppIcon: View {
    let app: PhoneApp
    var size: CGFloat = 60
    var badge: Int? = nil
    var dot = false
    var locked = false

    var body: some View {
        let accent = app.mbAccent
        let shape = RoundedRectangle(cornerRadius: size * 0.233, style: .continuous)
        ZStack {
            Color.clear
                .frame(width: size, height: size)
                .mbGlass(shape, tint: accent.color.opacity(0.14))
            shape.strokeBorder(MB.cardEdge, lineWidth: MB.Stroke.hair)
            shape
                .strokeBorder(LinearGradient(colors: [MB.cardTopLight, .clear], startPoint: .topLeading, endPoint: .center), lineWidth: MB.Stroke.hair)
                .padding(MB.Stroke.hair)
            MBIconView(app.mbIcon, size: size * 0.43, color: accent.glyph)
        }
        .frame(width: size, height: size)
        .saturation(locked ? 0 : 1)
        .opacity(locked ? 0.5 : 1)
        .overlay(alignment: .bottomTrailing) {
            if locked { MBIconView(.lock, size: 14, color: MB.inkSoft).padding(4) }
        }
        .overlay(alignment: .topTrailing) {
            if let badge, badge > 0, !locked {
                MBBadge(count: badge).offset(x: 6, y: -6)
            } else if dot, !locked {
                MBNewDot().offset(x: 3, y: -3)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(app.title)
        .accessibilityValue(locked ? "" : (badge.map { "\($0) new" } ?? (dot ? "New" : "")))
        .accessibilityHint(locked ? "Locked" : "")
        .accessibilityAddTraits(.isButton)
    }
}

struct MBAppIconButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.94 : 1)
            .animation(configuration.isPressed ? MBMotion.pressDown : MBMotion.release, value: configuration.isPressed)
    }
}
