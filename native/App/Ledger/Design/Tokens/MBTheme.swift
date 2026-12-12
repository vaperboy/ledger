import SwiftUI
import Simulation

enum MBCardStyle: Equatable, Sendable {
    case solid, tinted, outlined
}

struct MBTheme: Equatable {
    let id: String
    let title: String
    let background: SeasonReward?
    let blur: CGFloat
    let darken: Double
    let accent: MBAccent
    let cardStyle: MBCardStyle
    let ground: Color
    let cardFill: Color
    let cardEdge: Color
    let wellFill: Color
    let chromeFill: Color
    let glassFill: Color
    let glassFillStrong: Color

    static let standard = MBTheme(
        id: "screen.default", title: "Midnight", background: nil, blur: 14, darken: 0.62, accent: .brass, cardStyle: .solid,
        ground: MB.ground,
        cardFill: Color(hex: 0x16130F, opacity: 0.92, paper: 0xFBF8F2, paperOpacity: 0.94),
        cardEdge: Color(hex: 0xF6EAD4, opacity: 0.16, paper: 0xDDD5C6),
        wellFill: Color(hex: 0xFFFFFF, opacity: 0.06, paper: 0x1A1916, paperOpacity: 0.05),
        chromeFill: Color(hex: 0x15130F, opacity: 0.96),
        glassFill: MB.glassFill, glassFillStrong: MB.glassFillStrong)

    static func resolve(backgroundID: String?) -> MBTheme {
        let item: MBSkinItem = MBSkinCatalog.background(backgroundID)
        let reward: SeasonReward? = SeasonRewards.item(item.id)
        if item.id == MBSkinCatalog.defaultBackground.id {
            return standard.with(background: reward.flatMap(drawable))
        }
        guard let reward else { return standard }
        return derived(item: item, reward: reward)
    }

    private func with(background: SeasonReward?) -> MBTheme {
        MBTheme(id: id, title: title, background: background, blur: blur, darken: darken, accent: accent, cardStyle: cardStyle, ground: ground,
                cardFill: cardFill, cardEdge: cardEdge, wellFill: wellFill, chromeFill: chromeFill, glassFill: glassFill, glassFillStrong: glassFillStrong)
    }

    private static func drawable(_ reward: SeasonReward) -> SeasonReward? {
        #if canImport(UIKit)
        return CosmeticArt.tallSource(reward) == nil ? nil : reward
        #else
        return nil
        #endif
    }

    private static func derived(item: MBSkinItem, reward: SeasonReward) -> MBTheme {
        let seed: Int = item.id.unicodeScalars.reduce(0) { (sum: Int, s: Unicode.Scalar) -> Int in (sum &* 31 &+ Int(s.value)) % 9973 }
        let style: MBCardStyle = [MBCardStyle.solid, .tinted, .outlined][seed % 3]
        let hue: UInt32 = reward.colors.first ?? 0xD6B889
        let lightHue: UInt32 = mix(hue, 0x000000, 0.35)
        let ink: UInt32 = mix(hue, 0x000000, 0.88)
        let accent = MBAccent(color: Color(hex: hue), ink: Color(hex: ink), light: Color(hex: lightHue))
        let base: UInt32 = mix(hue, 0x0B0A09, 0.9)
        return MBTheme(
            id: item.id, title: item.title, background: reward, blur: CGFloat(12 + (seed % 3) * 4), darken: 0.58 + Double(seed % 3) * 0.04,
            accent: accent, cardStyle: style, ground: Color(hex: mix(hue, 0x0B0A09, 0.94)),
            cardFill: Color(hex: base, opacity: 0.92, paper: 0xFBF8F2, paperOpacity: 0.94),
            cardEdge: Color(hex: hue, opacity: 0.30, paper: 0xDDD5C6),
            wellFill: Color(hex: 0xFFFFFF, opacity: 0.06, paper: 0x1A1916, paperOpacity: 0.05),
            chromeFill: Color(hex: mix(hue, 0x0B0A09, 0.92), opacity: 0.96),
            glassFill: Color(hex: mix(hue, 0x0B0A09, 0.9), paper: 0xEAE3D6),
            glassFillStrong: Color(hex: mix(hue, 0x0B0A09, 0.93), paper: 0xE2DACB))
    }

    private static func mix(_ a: UInt32, _ b: UInt32, _ keep: Double) -> UInt32 {
        func channel(_ shift: UInt32) -> UInt32 {
            let x = Double((a >> shift) & 0xFF)
            let y = Double((b >> shift) & 0xFF)
            return UInt32(max(0, min(255, (x * (1 - keep) + y * keep).rounded())))
        }
        return (channel(16) << 16) | (channel(8) << 8) | channel(0)
    }
}

private struct MBThemeKey: EnvironmentKey { static let defaultValue: MBTheme = .standard }

extension EnvironmentValues {
    var mbTheme: MBTheme {
        get { self[MBThemeKey.self] }
        set { self[MBThemeKey.self] = newValue }
    }
}

extension View {
    func mbTheme(backgroundID: String?) -> some View {
        environment(\.mbTheme, MBTheme.resolve(backgroundID: backgroundID))
    }
}
