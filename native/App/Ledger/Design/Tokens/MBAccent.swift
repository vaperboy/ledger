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

    static let brass = MBAccent(color: Color(hex: 0xD6B889), ink: Color(hex: 0x1A1308), light: Color(hex: 0xD6B889))

    static let civic = MBAccent(0x86A9DA, 0x07182C, 0x3E5F96)
    static let pledge = MBAccent(0xD9788A, 0x2B0A12, 0x8F3246)
    static let ballot = MBAccent(0x6F97F2, 0x06122E, 0x2F4FB0)
    static let oval = MBAccent(0xE2B46A, 0x2A1A04, 0x7A2E3A)
    static let shadow = MBAccent(0xE2A53A, 0x1F1400, 0x5A4210)
    static let docket = MBAccent(0xB4C0D0, 0x0F1620, 0x5A6A82)
    static let passport = MBAccent(0xEDA98A, 0x1D120E, 0xA86A4E)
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
        case .bank: return .brass
        case .stats: return MBAccent(0x8FB3D9, 0x07182C, 0x5F7FA8)
        case .atlas: return MBAccent(0x5E9BEA, 0x05142B, 0x2F5FA8)
        case .market: return MBAccent(0x7AC8E0, 0x052029, 0x3E8BA0)
        case .luxury: return MBAccent(0xE8B9A0, 0x2A140A, 0xB8806A)
        case .marketplace: return MBAccent(0x3DBDB4, 0x03211F, 0x1E7E78)
        case .auctions: return MBAccent(0xE0935A, 0x2A1304, 0xA85F2E)
        case .airStay: return MBAccent(0xF0647A, 0x2B060D, 0xB83A4E)
        case .techPro: return MBAccent(0xC6F04D, 0x1A2400, 0x7FA020)
        case .store: return MBAccent(0xF0D49A, 0x1A1308, 0xF0D49A)
        case .competition: return MBAccent(0xC98A6B, 0x2A1308, 0x8F5A3E)
        case .rankings: return MBAccent(0xF2CF63, 0x2A1F00, 0xB8962E)
        case .world: return MBAccent(0x86A9DA, 0x07182C, 0x3E5F96)
        case .inbox: return MBAccent(0xE0A878, 0x2A1606, 0xA8743E)
        case .news: return MBAccent(0xEDE6D6, 0x1C1A17, 0x9A927E)
        case .desk, .profile, .season: return .brass
        case .settings: return MBAccent(0xA8A39A, 0x15130F, 0x6E6A62)
        case .admin: return MBAccent(0xF2B84B, 0x1A1204, 0xA87A1E)
        }
    }
}

extension MBAccent {
    var glyph: Color {
        let c = color.resolve(in: EnvironmentValues())
        return Color(.sRGBLinear, red: Double(c.linearRed) * 0.8 + 0.2, green: Double(c.linearGreen) * 0.8 + 0.2, blue: Double(c.linearBlue) * 0.8 + 0.2, opacity: Double(c.opacity))
    }
}
