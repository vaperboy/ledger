import SwiftUI

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        let r = Double((hex >> 16) & 0xFF) / 255
        let g = Double((hex >> 8) & 0xFF) / 255
        let b = Double(hex & 0xFF) / 255
        self.init(.sRGB, red: r, green: g, blue: b, opacity: opacity)
    }
}

/// The game's one set of colour tokens (Midnight Brass). Every colour in the app comes from here.
enum MB {
    // MARK: Ground and card fills
    static let ground = Color(hex: 0x0B0A09)
    static let groundDeep = Color(hex: 0x090807)
    static let groundGlow = Color(hex: 0xD6B889)
    static let cardTop = Color(hex: 0x171411)
    static let cardBottom = Color(hex: 0x171411)
    /// Retired: cards have no inner glow; draws nothing.
    static let cardGlow = Color(hex: 0xD6B889, opacity: 0)
    static let cardTopLight = Color(hex: 0xFFFFFF, opacity: 0.14)
    static let well = Color(hex: 0xFFFFFF, opacity: 0.04)
    static let glassFill = Color(hex: 0xFFFFFF, opacity: 0.08)
    static let glassFillStrong = Color(hex: 0x28241F, opacity: 0.38)
    static let cardFill = Color(hex: 0xFFFFFF, opacity: 0.07)
    static let cardHair = Color(hex: 0xFFFFFF, opacity: 0.08)
    static let chromeTop = Color(hex: 0x1E1A16, opacity: 0.80)
    static let chromeBottom = Color(hex: 0x1E1A16, opacity: 0.80)
    static let pillTop = Color(hex: 0xFFFFFF, opacity: 0.08)
    static let pillBottom = Color(hex: 0xFFFFFF, opacity: 0.08)
    static let onGoldTop = Color(hex: 0x221C13)
    static let onGoldBottom = Color(hex: 0x221C13)
    static let glassTop = Color(hex: 0x0F0D0B, opacity: 0.90)
    static let glassMid = Color(hex: 0x0F0D0B, opacity: 0.90)
    static let glassBottom = Color(hex: 0x0F0D0B, opacity: 0.90)
    static let pictureShade = Color(hex: 0x110F0D, opacity: 0.55)
    static let statusPillFill = Color(hex: 0x0E0C0A, opacity: 0.78)
    static let scrim = Color(hex: 0x000000, opacity: 0.60)
    static let scrimNight = Color(hex: 0x05060A, opacity: 0.45)
    static let portraitWell = Color(hex: 0x241E17)

    // MARK: Hairlines and edges
    static let hair = Color(hex: 0xF6EAD4, opacity: 0.10)
    static let hairFaint = Color(hex: 0xF6EAD4, opacity: 0.09)
    static let hairStrong = Color(hex: 0xF6EAD4, opacity: 0.14)
    static let gridLine = Color(hex: 0xF6EAD4, opacity: 0.085)
    static let edgeHi = Color(hex: 0xFFFFFF, opacity: 0.22)
    static let edgeMid = Color(hex: 0xFFFFFF, opacity: 0.04)
    static let edgeMid2 = Color(hex: 0xFFFFFF, opacity: 0.04)
    static let edgeLow = Color(hex: 0xFFFFFF, opacity: 0.08)
    static let brassEdgeHi = Color(hex: 0xF0D49A, opacity: 0.55)
    static let brassEdgeMid = Color(hex: 0xF0D49A, opacity: 0.10)
    static let brassEdgeLow = Color(hex: 0xF0D49A, opacity: 0.28)

    /// Glass card hairline, lit from the top left.
    static let cardEdge = LinearGradient(
        stops: [
            .init(color: edgeHi, location: 0),
            .init(color: edgeMid, location: 0.38),
            .init(color: edgeMid2, location: 0.62),
            .init(color: edgeLow, location: 1),
        ],
        startPoint: .topLeading, endPoint: .bottomTrailing)
    /// Brass hairline of a dark pill.
    static let brassEdge = LinearGradient(
        stops: [
            .init(color: brassEdgeHi, location: 0),
            .init(color: brassEdgeMid, location: 0.5),
            .init(color: brassEdgeLow, location: 1),
        ],
        startPoint: .topLeading, endPoint: .bottomTrailing)

    // MARK: Ivory inks
    static let ink = Color(hex: 0xF3F0E9)
    static let inkBright = Color(hex: 0xF8F5EE)
    static let inkSoft = Color(hex: 0xF3F0E9, opacity: 0.62)
    static let inkFaint = Color(hex: 0xF3F0E9, opacity: 0.50)
    static let inkOnPicture = Color(hex: 0xF8F0E0, opacity: 0.86)

    // MARK: The brass family
    static let brass = Color(hex: 0xD6B889)
    static let brassHi = Color(hex: 0xF0D49A)
    static let brassLo = Color(hex: 0x9B7B49)
    static let brassPale = Color(hex: 0xF6E2B2)
    static let brassSpark = Color(hex: 0xFFF1CC)
    static let brassLine = Color(hex: 0xE9CE98)
    static let brassInk = Color(hex: 0x1A1308)
    static let brassInkSoft = Color(hex: 0x1A1308, opacity: 0.80)
    /// Retired gradient stops kept as names; all equal `brass`, so a gradient built from them is flat.
    static let lit1 = Color(hex: 0xD6B889)
    static let lit2 = Color(hex: 0xD6B889)
    static let lit3 = Color(hex: 0xD6B889)
    static let lit4 = Color(hex: 0xD6B889)
    static let feat1 = Color(hex: 0xD6B889)
    static let feat2 = Color(hex: 0xD6B889)
    static let feat3 = Color(hex: 0xD6B889)
    static let feat4 = Color(hex: 0xD6B889)
    static let thumbTop = Color(hex: 0xD6B889)
    static let thumbBottom = Color(hex: 0xD6B889)
    static let brassDimTop = Color(hex: 0xD6B889, opacity: 0.45)
    static let brassDimBottom = Color(hex: 0xD6B889, opacity: 0.45)
    static let brassWash = Color(hex: 0xD6B889, opacity: 0.07)
    static let brassWashEdge = Color(hex: 0xD6B889, opacity: 0.30)
    static let buttonTint = Color(hex: 0xD6B889, opacity: 0.10)
    static let buttonTintSoft = Color(hex: 0xD6B889, opacity: 0.06)
    static let bankGold1 = Color(hex: 0x8A6A2B)
    static let bankGold2 = Color(hex: 0x6E5222)
    static let bankGold3 = Color(hex: 0x3E2D10)
    static let bankGold = LinearGradient(colors: [bankGold1, bankGold2, bankGold3], startPoint: .topLeading, endPoint: .bottomTrailing)
    static let bankSpecular = Color(hex: 0xFFF1CC, opacity: 0.38)
    static let selectedTop = Color(hex: 0xFFFFFF, opacity: 0.09)
    static let selectedBottom = Color(hex: 0xFFFFFF, opacity: 0.09)
    static let selectedEdge = Color(hex: 0xD6B889, opacity: 0.55)
    static let sheen = Color(hex: 0xFFFFFF, opacity: 0.30)

    /// Flat gold: the main action fill, the chart line, the travelled part of a rail.
    static let litBrass = Color(hex: 0xD6B889)
    /// Tint of the gold feature card.
    static let featureGold = Color(hex: 0xD6B889, opacity: 0.16)
    /// The level badge.
    static let thumb = Color(hex: 0xD6B889)

    // MARK: Glow colours
    /// Retired glows draw nothing.
    static let glowChip = Color.clear
    static let glowSelected = Color.clear
    static let glowFeature = Color.clear
    static let glowWide = Color.clear
    static let glowGain = Color.clear
    static let glowLoss = Color.clear
    static let glowAction = Color(hex: 0xF0D49A, opacity: 0.30)
    static let glowEdge = Color(hex: 0xF0D49A, opacity: 0.34)
    static let glowHot = Color(hex: 0xF0D49A, opacity: 0.55)

    // MARK: Meaning colours
    static let gain = Color(hex: 0x5AD79B)
    static let gainInk = Color(hex: 0x06281A)
    static let loss = Color(hex: 0xF28D7C)
    static let lossInk = Color(hex: 0x2B0B06)
    static let caution = Color(hex: 0xF3B562)
    static let cautionInk = Color(hex: 0x2A1903)
    static let info = Color(hex: 0x8DB7F0)
    static let infoInk = Color(hex: 0x07182C)
    static let series4 = Color(hex: 0xC97B5A)
    static let series5 = Color(hex: 0x9B86C4)

    // MARK: Alarm palette
    static let alarm = Color(hex: 0xE5463A)
    static let alarmHi = Color(hex: 0xFF7A68)
    static let alarmLo = Color(hex: 0x7A1810)
    static let alarmGround = Color(hex: 0x120605)
    static let alarmInk = Color(hex: 0xFFE9E4)
    static let alarmGlow = Color(hex: 0xE5463A, opacity: 0.40)
    /// Red on top, gold at the foot.
    static let alarmEdge = LinearGradient(
        stops: [
            .init(color: Color(hex: 0xFF7A68), location: 0),
            .init(color: Color(hex: 0xE5463A, opacity: 0.85), location: 0.14),
            .init(color: Color(hex: 0xF0D49A, opacity: 0.30), location: 0.42),
            .init(color: Color(hex: 0xF0D49A, opacity: 0.22), location: 0.62),
            .init(color: Color(hex: 0xF0D49A, opacity: 0.90), location: 1),
        ],
        startPoint: .top, endPoint: .bottom)

    // MARK: Helpers
    /// Colour of a tone word used by summaries: "good", "bad", "warn"; anything else is quiet.
    static func tone(_ name: String) -> Color {
        switch name {
        case "good": return gain
        case "bad": return loss
        case "warn": return caution
        default: return inkSoft
        }
    }

    /// Gain, loss or quiet by the sign of a change.
    static func change(_ v: Double) -> Color {
        v > 0.0000001 ? gain : v < -0.0000001 ? loss : inkSoft
    }

    /// Notebook cover tint by name; cosmetic, not a meaning colour.
    static func cover(_ name: String) -> Color {
        switch name {
        case "sage": return Color(hex: 0x86B4A0)
        case "clay": return Color(hex: 0xC8706A)
        case "slate": return Color(hex: 0x7F9BC4)
        case "ink": return Color(hex: 0x9A94C4)
        case "sand": return Color(hex: 0xD0A86F)
        case "moss": return Color(hex: 0x86B890)
        default: return brass
        }
    }
}

extension MB {
    static let buttonTint = brass.opacity(0.14)
    static let buttonTintSoft = brass.opacity(0.07)
}
