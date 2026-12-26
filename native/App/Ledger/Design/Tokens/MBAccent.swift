import SwiftUI

struct MBAccent: Equatable {
    let color: Color
    let ink: Color
    let light: Color

    fileprivate init(_ color: UInt32, _ ink: UInt32, _ light: UInt32) {
        self.color = Color(hex: color)
        self.ink = Color(hex: ink)
        self.light = Color(hex: light)
    }

    init(color: Color, ink: Color, light: Color) {
        self.color = color
        self.ink = ink
        self.light = light
    }

    static let phoneHome = MBAccent(0xA6B0B5, 0x071417, 0x5E6A72)

    static let brass = MBAccent(color: Color(hex: 0xD6B889), ink: Color(hex: 0x1A1308), light: Color(hex: 0xD6B889))

    static let civic = MBAccent(0x86A9DA, 0x07182C, 0x3E5F96)
    static let pledge = MBAccent(0xD9788A, 0x2B0A12, 0x8F3246)
    static let ballot = MBAccent(0x6F97F2, 0x06122E, 0x2F4FB0)
    static let oval = MBAccent(0xE2B46A, 0x2A1A04, 0x7A2E3A)
    static let shadow = MBAccent(0xE2A53A, 0x1F1400, 0x5A4210)
    static let docket = MBAccent(0xB4C0D0, 0x0F1620, 0x5A6A82)
    static let passport = MBAccent(0xEDA98A, 0x1D120E, 0xA86A4E)
    static let store = MBAccent(0xF0D49A, 0x1A1308, 0xF0D49A)
    static let news = MBAccent(0xEDE6D6, 0x1C1A17, 0x9A927E)
}

private struct MBAccentKey: EnvironmentKey { static let defaultValue: MBAccent = .brass }

extension EnvironmentValues {
    var mbAccent: MBAccent {
        get { self[MBAccentKey.self] }
        set { self[MBAccentKey.self] = newValue }
    }
}

extension PhoneApp {
    var mbAccent: MBAccent {
        switch self {
        case .bank: return MBAccent(0x75BDF2, 0x071417, 0x1E5E98)
        case .atlas: return MBAccent(0x83A9EE, 0x071417, 0x2F5FA8)
        case .market: return MBAccent(0x55D6C5, 0x071417, 0x1E7E78)
        case .luxury: return MBAccent(0xEAB69F, 0x071417, 0xB8806A)
        case .marketplace: return MBAccent(0x64D4C8, 0x071417, 0x1E7E78)
        case .airStay: return MBAccent(0xEE8CA9, 0x071417, 0xB83A4E)
        case .rankings: return MBAccent(0xEAC66D, 0x071417, 0xB8962E)
        case .reviews: return MBAccent(0xFFD21F, 0x071417, 0xB8962E)
        case .inbox: return MBAccent(0xE9BFA5, 0x071417, 0xA8743E)
        case .profile: return MBAccent(0xB9A4DC, 0x071417, 0x6A4FA0)
        case .goals: return MBAccent(0xE6C78B, 0x071417, 0xA8873E)
        case .settings: return MBAccent(0xB5BEC4, 0x071417, 0x5E6A72)
        case .admin: return MBAccent(0xEBC477, 0x071417, 0xA87A1E)
        }
    }
}

extension MBAccent {
    var glyph: Color {
        let c = color.resolve(in: EnvironmentValues())
        return Color(.sRGBLinear, red: Double(c.linearRed) * 0.8 + 0.2, green: Double(c.linearGreen) * 0.8 + 0.2, blue: Double(c.linearBlue) * 0.8 + 0.2, opacity: Double(c.opacity))
    }
}
