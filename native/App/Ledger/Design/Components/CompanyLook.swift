import SwiftUI
import Simulation

enum LookContrast {
    static let white: UInt32 = 0xFFFFFF
    static let darkInk: UInt32 = 0x17130A
    static let ground: UInt32 = 0x0B0F18
    static let reading: Double = 4.5

    static func linear(_ v: Double) -> Double { v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4) }

    static func encoded(_ l: Double) -> Double { l <= 0.0031308 ? l * 12.92 : 1.055 * pow(l, 1 / 2.4) - 0.055 }

    static func luminance(red: Double, green: Double, blue: Double) -> Double {
        0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue)
    }

    static func luminance(_ hex: UInt32) -> Double {
        luminance(red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
    }

    static func ratio(_ a: Double, _ b: Double) -> Double { (max(a, b) + 0.05) / (min(a, b) + 0.05) }

    static func ratio(_ a: UInt32, _ b: UInt32) -> Double { ratio(luminance(a), luminance(b)) }

    static func veiled(_ background: Double, veil: Double, alpha: Double) -> Double {
        linear(encoded(background) * (1 - alpha) + encoded(veil) * alpha)
    }

    static func scrim(over background: Double, ink: Double, veil: Double) -> Double {
        var alpha: Double = 0
        while alpha < 1 && ratio(ink, veiled(background, veil: veil, alpha: alpha)) < reading { alpha += 0.02 }
        return min(alpha, 1)
    }

    static func shade(_ colour: UInt32, toward target: UInt32, until passes: (UInt32) -> Bool) -> UInt32 {
        var step: Double = 0
        var out: UInt32 = colour
        while !passes(out) && step < 1 {
            step = min(1, step + 0.04)
            out = EmblemCatalog.mix(colour, target, step)
        }
        return out
    }

    struct PlateInk: Equatable {
        var dark: Bool
        var scrim: Double
    }

    static func plateInk(low: Double, high: Double) -> PlateInk {
        let dark: Double = luminance(darkInk)
        if ratio(dark, low) >= reading { return PlateInk(dark: true, scrim: 0) }
        if ratio(1, high) >= reading { return PlateInk(dark: false, scrim: 0) }
        let lighten: Double = scrim(over: low, ink: dark, veil: 1)
        let darken: Double = scrim(over: high, ink: 1, veil: 0)
        return lighten <= darken ? PlateInk(dark: true, scrim: lighten) : PlateInk(dark: false, scrim: darken)
    }
}

struct CompanyPalette: Equatable {
    var top: UInt32
    var bottom: UInt32
    var ground: UInt32
    var accent: UInt32
    var accentInk: UInt32
    var gain: UInt32 = 0xA8EBC2
    var loss: UInt32 = 0xFFB3A8

    static func of(hue: String, tradeID: String) -> CompanyPalette {
        if let banner = bannerColours(hue) { return make(top: banner.top, bottom: banner.bottom) }
        let chosen: EmblemCatalog.Family? = EmblemCatalog.families[hue]
        let trade: EmblemSpec = EmblemCatalog.trade(tradeID) ?? EmblemCatalog.neutral
        return make(top: chosen?.top ?? trade.top, bottom: chosen?.bottom ?? trade.bottom)
    }

    static func bannerColours(_ bannerID: String) -> (top: UInt32, bottom: UInt32)? {
        guard !bannerID.isEmpty else { return nil }
        if let colors = SeasonRewards.item(bannerID)?.colors, let first = colors.first {
            return (first, colors.count > 1 ? colors[1] : EmblemCatalog.mix(first, 0x000000, 0.7))
        }
        return MBGlassTintTable.hex[bannerID].map { (c: UInt32) -> (top: UInt32, bottom: UInt32) in (c, EmblemCatalog.mix(c, 0x000000, 0.7)) }
    }

    static func make(top: UInt32, bottom: UInt32) -> CompanyPalette {
        let white: UInt32 = LookContrast.white
        let lifted: UInt32 = LookContrast.shade(top, toward: 0x000000) { (c: UInt32) -> Bool in LookContrast.ratio(white, c) >= LookContrast.reading }
        let deep: UInt32 = LookContrast.shade(bottom, toward: 0x000000) { (c: UInt32) -> Bool in LookContrast.ratio(white, c) >= 8 }
        let ground: UInt32 = LookContrast.shade(EmblemCatalog.mix(deep, LookContrast.ground, 0.5), toward: LookContrast.ground) { (c: UInt32) -> Bool in
            LookContrast.ratio(white, c) >= 14
        }
        let accent: UInt32 = LookContrast.shade(EmblemCatalog.mix(top, white, 0.45), toward: white) { (c: UInt32) -> Bool in LookContrast.ratio(c, ground) >= 7 }
        let ink: UInt32 = LookContrast.shade(EmblemCatalog.mix(deep, 0x000000, 0.45), toward: 0x000000) { (c: UInt32) -> Bool in
            LookContrast.ratio(accent, c) >= LookContrast.reading
        }
        return CompanyPalette(top: lifted, bottom: deep, ground: ground, accent: accent, accentInk: ink)
    }
}

struct CompanyLook: Equatable {
    var top: Color
    var bottom: Color
    var ground: Color
    var accent: Color
    var accentInk: Color

    static func of(hue: String, tradeID: String) -> CompanyLook {
        let p: CompanyPalette = CompanyPalette.of(hue: hue, tradeID: tradeID)
        return CompanyLook(top: Color(hex: p.top), bottom: Color(hex: p.bottom), ground: Color(hex: p.ground), accent: Color(hex: p.accent),
                           accentInk: Color(hex: p.accentInk))
    }

    var accentPair: MBAccent { MBAccent(color: accent, ink: accentInk, light: accent) }

    var gain: Color { Color(hex: 0xA8EBC2) }
    var loss: Color { Color(hex: 0xFFB3A8) }
    var ink: Color { Color(hex: LookContrast.white) }
    var soft: Color { Color(hex: 0xD5D9E4) }
    var tile: Color { Color(hex: LookContrast.white, opacity: 0.09) }
}
