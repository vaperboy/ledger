import SwiftUI
import UIKit

struct TabPalette: Equatable, Sendable {
    var bar: Color
    var ink: Color
    var accent: Color
    var accentInk: Color
    var ground: Color
    var floor: Color
    var behind: Color? = nil
    var open = false

    init(bar: Color, ink: Color, accent: Color, accentInk: Color, ground: Color) {
        self.bar = bar
        self.ink = ink
        self.accent = accent
        self.accentInk = accentInk
        self.ground = ground
        self.floor = ground
    }

    init(look: MBAppLook) {
        let tinted: Bool = look.id == MBAppLook.phoneHome.id || look.id == MBAppLook.goals.id
        self.init(bar: look.surface, ink: look.ink, accent: tinted ? look.barTint : look.accent, accentInk: look.onAccent, ground: look.ground)
    }

    init(player look: PlayerLook) {
        self.init(bar: look.panel, ink: look.ink, accent: look.accent, accentInk: look.buttonInk, ground: look.ground)
        if !look.isDark { behind = LookTone.scrimColour.color }
    }

    init(company look: CompanyLook) {
        self.init(bar: look.bottom, ink: look.ink, accent: look.accent, accentInk: look.accentInk, ground: look.ground)
    }

    static let map: TabPalette = {
        var made = TabPalette(bar: Color(hex: 0x10291D), ink: Color(hex: 0xE6F0E8), accent: Color(hex: 0xF2C55C),
                              accentInk: Color(hex: 0x231D05), ground: Color(hex: 0x10291D))
        made.open = true
        return made
    }()

    static let store = TabPalette(bar: Color(hex: 0x1C3967), ink: Color(hex: 0xDCE9FF), accent: Color(hex: 0xF7C544),
                                  accentInk: Color(hex: 0x2A1C02), ground: Color(hex: 0x0D1D3A))
}

struct TabTint: Equatable, Sendable {
    var r: Double
    var g: Double
    var b: Double

    static let white = TabTint(r: 1, g: 1, b: 1)
    static let black = TabTint(r: 0, g: 0, b: 0)

    init(r: Double, g: Double, b: Double) {
        self.r = r
        self.g = g
        self.b = b
    }

    init(_ color: Color, over under: TabTint = .black) {
        var red: CGFloat = 0
        var green: CGFloat = 0
        var blue: CGFloat = 0
        var alpha: CGFloat = 0
        UIColor(color).getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        self = under.mix(TabTint(r: Double(red), g: Double(green), b: Double(blue)), Double(alpha))
    }

    var color: Color { Color(.sRGB, red: r, green: g, blue: b, opacity: 1) }

    func mix(_ other: TabTint, _ t: Double) -> TabTint {
        TabTint(r: r + (other.r - r) * t, g: g + (other.g - g) * t, b: b + (other.b - b) * t)
    }

    var luminance: Double {
        func linear(_ c: Double) -> Double { c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
        return 0.2126 * linear(r) + 0.7152 * linear(g) + 0.0722 * linear(b)
    }

    func contrast(_ other: TabTint) -> Double {
        let a: Double = luminance
        let c: Double = other.luminance
        return (max(a, c) + 0.05) / (min(a, c) + 0.05)
    }
}

struct TabShades: Equatable, Sendable {
    static let readable: Double = 4.5

    var bar: TabTint
    var ink: TabTint
    var accent: TabTint
    var accentInk: TabTint
    var ground: TabTint
    var floor: TabTint
    var behind: TabTint
    var open: Double = 0

    init(bar: TabTint, ink: TabTint, accent: TabTint, accentInk: TabTint, ground: TabTint, floor: TabTint? = nil, behind: TabTint? = nil) {
        self.bar = bar
        self.ink = ink
        self.accent = accent
        self.accentInk = accentInk
        self.ground = ground
        self.floor = floor ?? ground
        self.behind = behind ?? ground
    }

    init(_ palette: TabPalette) {
        let under: TabTint = TabTint(palette.ground, over: TabTint(MB.ground))
        let surface: TabTint = TabTint(palette.bar, over: under)
        let drop: TabTint = TabTint(palette.accent, over: surface)
        self.init(bar: surface,
                  ink: Self.legible(TabTint(palette.ink, over: surface), on: surface, either: []),
                  accent: drop,
                  accentInk: Self.legible(TabTint(palette.accentInk, over: drop), on: drop, either: []),
                  ground: under,
                  floor: TabTint(palette.floor, over: under),
                  behind: palette.behind.map { (c: Color) -> TabTint in TabTint(c, over: under) })
        open = palette.open ? 1 : 0
    }

    var isLight: Bool { bar.luminance > 0.4 }

    static func legible(_ wanted: TabTint, on back: TabTint, either: [TabTint]) -> TabTint {
        if wanted.contrast(back) >= readable { return wanted }
        let best: TabTint? = either.max { (a: TabTint, b: TabTint) -> Bool in a.contrast(back) < b.contrast(back) }
        if let best, best.contrast(back) >= readable { return best }
        return TabTint.white.contrast(back) >= TabTint.black.contrast(back) ? .white : .black
    }

    static func flips<Key: Hashable>(_ old: [Key: TabShades], _ new: [Key: TabShades]) -> Bool {
        new.contains { (key: Key, value: TabShades) -> Bool in old[key].map { (was: TabShades) -> Bool in was.isLight != value.isLight } ?? false }
    }

    static func blend(_ a: TabShades, _ b: TabShades, _ t: Double) -> TabShades {
        let k: Double = min(max(t, 0), 1)
        let s: Double = a.isLight == b.isLight ? k * k * (3 - 2 * k) : (k < 0.5 ? 0 : 1)
        let bar: TabTint = a.bar.mix(b.bar, s)
        let accent: TabTint = a.accent.mix(b.accent, s)
        var made = TabShades(bar: bar,
                         ink: legible(a.ink.mix(b.ink, s), on: bar, either: [a.ink, b.ink]),
                         accent: accent,
                         accentInk: legible(a.accentInk.mix(b.accentInk, s), on: accent, either: [a.accentInk, b.accentInk]),
                         ground: a.ground.mix(b.ground, s),
                         floor: a.floor.mix(b.floor, s),
                         behind: a.behind.mix(b.behind, s))
        made.open = a.open + (b.open - a.open) * s
        return made
    }

    static let plain = TabShades(TabPalette(look: .phoneHome))
}

struct TabPaletteKey: PreferenceKey {
    static let defaultValue: TabPalette? = nil

    static func reduce(value: inout TabPalette?, nextValue: () -> TabPalette?) {
        value = nextValue() ?? value
    }
}

extension View {
    func tabPalette(_ palette: TabPalette?) -> some View {
        preference(key: TabPaletteKey.self, value: palette)
    }
}

extension TabTravel {
    var blendedShades: TabShades {
        let now: TabBlend = blend
        let a: TabShades = shades[now.from] ?? .plain
        let b: TabShades = shades[now.to] ?? a
        return TabShades.blend(a, b, now.t)
    }
}
