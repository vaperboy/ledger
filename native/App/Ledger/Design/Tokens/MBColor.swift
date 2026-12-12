import SwiftUI
import UIKit

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        let r = Double((hex >> 16) & 0xFF) / 255
        let g = Double((hex >> 8) & 0xFF) / 255
        let b = Double(hex & 0xFF) / 255
        self.init(.sRGB, red: r, green: g, blue: b, opacity: opacity)
    }

    init(hex: UInt32, opacity: Double = 1, paper: UInt32, paperOpacity: Double = 1) {
        let night = UIColor(hex: hex, alpha: opacity)
        let day = UIColor(hex: paper, alpha: paperOpacity)
        self.init(uiColor: UIColor { (traits: UITraitCollection) -> UIColor in traits.userInterfaceStyle == .light ? day : night })
    }
}

extension UIColor {
    convenience init(hex: UInt32, alpha: Double) {
        self.init(red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: CGFloat(alpha))
    }
}

enum MB {
    static let paper = Color(hex: 0xF4EFE6)
    static let paperEdge = Color(hex: 0xDDD5C6)
    static let paperOnButton = Color(hex: 0xFFFFFF)
    static let ground = Color(hex: 0x0B0A09)
    static let groundDeep = Color(hex: 0x090807)
    static let groundGlow = Color(hex: 0xD6B889)
    static let cardTop = Color(hex: 0x171411, paper: 0xFBF8F2)
    static let cardBottom = Color(hex: 0x171411, paper: 0xFBF8F2)
    static let cardGlow = Color(hex: 0xD6B889, opacity: 0)
    static let cardTopLight = Color(hex: 0xFFFFFF, opacity: 0.14)
    static let well = Color(hex: 0xFFFFFF, opacity: 0.04, paper: 0x1A1916, paperOpacity: 0.05)
    static let glassFill = Color(hex: 0x1F1E1D, paper: 0xEAE3D6)
    static let glassFillStrong = Color(hex: 0x161411, paper: 0xE2DACB)
    static let cardFill = Color(hex: 0xFFFFFF, opacity: 0.07, paper: 0xFFFFFF, paperOpacity: 0.55)
    static let cardHair = Color(hex: 0xFFFFFF, opacity: 0.08, paper: 0x1A1916, paperOpacity: 0.10)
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
    static let picturePlate = Color(hex: 0x0B0A09, opacity: 0.80)
    static let statusPillFill = Color(hex: 0x0E0C0A, opacity: 0.78)
    static let scrim = Color(hex: 0x000000, opacity: 0.60)
    static let scrimNight = Color(hex: 0x05060A, opacity: 0.45)
    static let portraitWell = Color(hex: 0x241E17)

    static let hair = Color(hex: 0xF6EAD4, opacity: 0.10, paper: 0xDDD5C6)
    static let hairFaint = Color(hex: 0xF6EAD4, opacity: 0.09, paper: 0xE4DDD0)
    static let hairStrong = Color(hex: 0xF6EAD4, opacity: 0.14, paper: 0xCFC6B4)
    static let gridLine = Color(hex: 0xF6EAD4, opacity: 0.085)
    static let edgeHi = Color(hex: 0xFFFFFF, opacity: 0.22)
    static let edgeMid = Color(hex: 0xFFFFFF, opacity: 0.04)
    static let edgeMid2 = Color(hex: 0xFFFFFF, opacity: 0.04)
    static let edgeLow = Color(hex: 0xFFFFFF, opacity: 0.08)
    static let brassEdgeHi = Color(hex: 0xF0D49A, opacity: 0.55)
    static let brassEdgeMid = Color(hex: 0xF0D49A, opacity: 0.10)
    static let brassEdgeLow = Color(hex: 0xF0D49A, opacity: 0.28)

    static let cardEdge = LinearGradient(
        stops: [
            .init(color: edgeHi, location: 0),
            .init(color: edgeMid, location: 0.38),
            .init(color: edgeMid2, location: 0.62),
            .init(color: edgeLow, location: 1),
        ],
        startPoint: .topLeading, endPoint: .bottomTrailing)
    static let brassEdge = LinearGradient(
        stops: [
            .init(color: brassEdgeHi, location: 0),
            .init(color: brassEdgeMid, location: 0.5),
            .init(color: brassEdgeLow, location: 1),
        ],
        startPoint: .topLeading, endPoint: .bottomTrailing)

    static let ink = Color(hex: 0xFAF8F3, paper: 0x1A1916)
    static let inkBright = Color(hex: 0xFFFFFF, paper: 0x12110F)
    static let inkSoft = Color(hex: 0xCFCCC4, paper: 0x3A362F)
    static let inkFaint = Color(hex: 0xB8B5AD, paper: 0x4A463E)

    static let brass = Color(hex: 0xD6B889, paper: 0x7A5620)
    static let brassHi = Color(hex: 0xF0D49A, paper: 0x6E4C18)
    static let brassLo = Color(hex: 0x9B7B49)
    static let brassPale = Color(hex: 0xF6E2B2, paper: 0x6E4C18)
    static let brassSpark = Color(hex: 0xFFF1CC)
    static let brassLine = Color(hex: 0xE9CE98)
    static let brassInk = Color(hex: 0x1A1308)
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
    static let buttonTint = Color(hex: 0xD6B889, opacity: 0.10, paper: 0x7A5620, paperOpacity: 0.10)
    static let buttonTintSoft = Color(hex: 0xD6B889, opacity: 0.06, paper: 0x7A5620, paperOpacity: 0.06)
    static let bankGold1 = Color(hex: 0x8A6A2B)
    static let bankGold2 = Color(hex: 0x6E5222)
    static let bankGold3 = Color(hex: 0x3E2D10)
    static let bankGold = LinearGradient(colors: [bankGold1, bankGold2, bankGold3], startPoint: .topLeading, endPoint: .bottomTrailing)
    static let bankSpecular = Color(hex: 0xFFF1CC, opacity: 0.10)
    static let selectedTop = Color(hex: 0xFFFFFF, opacity: 0.09)
    static let selectedBottom = Color(hex: 0xFFFFFF, opacity: 0.09)
    static let selectedEdge = Color(hex: 0xD6B889, opacity: 0.55)
    static let sheen = Color(hex: 0xFFFFFF, opacity: 0.30)

    static let litBrass = Color(hex: 0xD6B889)
    static let featureGold = Color(hex: 0xD6B889, opacity: 0.16)
    static let thumb = Color(hex: 0xD6B889)

    static let glowChip = Color.clear
    static let glowSelected = Color.clear
    static let glowFeature = Color.clear
    static let glowWide = Color.clear
    static let glowGain = Color.clear
    static let glowLoss = Color.clear
    static let glowAction = Color(hex: 0xF0D49A, opacity: 0.30)
    static let glowEdge = Color(hex: 0xF0D49A, opacity: 0.34)
    static let glowHot = Color(hex: 0xF0D49A, opacity: 0.55)

    static let gain = Color(hex: 0x5AD79B, paper: 0x1D6B44)
    static let gainInk = Color(hex: 0x06281A)
    static let loss = Color(hex: 0xF28D7C, paper: 0xA52F1E)
    static let lossInk = Color(hex: 0x2B0B06)
    static let caution = Color(hex: 0xF3B562, paper: 0x8A5200)
    static let cautionInk = Color(hex: 0x2A1903)
    static let info = Color(hex: 0x8DB7F0, paper: 0x1F5A94)
    static let infoInk = Color(hex: 0x07182C)
    static let series4 = Color(hex: 0xC97B5A)
    static let series5 = Color(hex: 0x9B86C4)

    static let alarm = Color(hex: 0xE5463A)
    static let badge = Color(hex: 0xFF3B30)
    static let badgeInk = Color(hex: 0xFFFFFF)
    static let alarmHi = Color(hex: 0xFF7A68)
    static let alarmLo = Color(hex: 0x7A1810)
    static let alarmGround = Color(hex: 0x120605)
    static let alarmInk = Color(hex: 0xFFE9E4)
    static let alarmGlow = Color(hex: 0xE5463A, opacity: 0.40)
    static let alarmEdge = LinearGradient(
        stops: [
            .init(color: Color(hex: 0xFF7A68), location: 0),
            .init(color: Color(hex: 0xE5463A, opacity: 0.85), location: 0.14),
            .init(color: Color(hex: 0xF0D49A, opacity: 0.30), location: 0.42),
            .init(color: Color(hex: 0xF0D49A, opacity: 0.22), location: 0.62),
            .init(color: Color(hex: 0xF0D49A, opacity: 0.90), location: 1),
        ],
        startPoint: .top, endPoint: .bottom)

    static func tone(_ name: String) -> Color {
        switch name {
        case "good": return gain
        case "bad": return loss
        case "warn": return caution
        default: return inkSoft
        }
    }

    static func change(_ v: Double) -> Color {
        v > 0.0000001 ? gain : v < -0.0000001 ? loss : inkSoft
    }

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
