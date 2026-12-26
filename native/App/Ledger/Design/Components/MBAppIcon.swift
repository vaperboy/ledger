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
        case .reviews: return .star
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

struct MBAppIcon: View {
    let app: PhoneApp
    var size: CGFloat = 60
    var locked = false

    static func corner(_ size: CGFloat) -> CGFloat { size * 0.233 }

    static func fill(_ app: PhoneApp) -> Color {
        app != .rankings && app.look.isLight ? app.look.accent : app.look.ground
    }

    static func glyph(_ app: PhoneApp) -> Color {
        app != .rankings && app.look.isLight ? app.look.onAccent : app.look.accent
    }

    static func picture(_ app: PhoneApp) -> String { "phone.icon." + app.rawValue }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Self.corner(size), style: .continuous)
        ZStack {
            if ArtIndex.has(Self.picture(app)) {
                ReadyPicture(source: MBArt.source(.file(Self.picture(app))), side: size)
            } else {
                shape.fill(Self.fill(app))
                shape.fill(LinearGradient(colors: [Color.white.opacity(0.16), Color.white.opacity(0)], startPoint: .top, endPoint: .bottom))
                MBIconView(app.mbIcon, size: size * 0.48, color: Self.glyph(app))
            }
        }
        .frame(width: size, height: size)
        .clipShape(shape)
        .overlay(shape.strokeBorder(Color.white.opacity(0.18), lineWidth: MB.Stroke.hair))
        .saturation(locked ? 0 : 1)
        .opacity(locked ? 0.55 : 1)
        .overlay(alignment: .bottomTrailing) {
            if locked {
                MBIconView(.lock, size: MB.Icon.s, color: Color.white)
                    .padding(MB.Space.xxs)
                    .background(Circle().fill(MB.scrim))
                    .padding(MB.Space.xxs)
            }
        }
    }
}
