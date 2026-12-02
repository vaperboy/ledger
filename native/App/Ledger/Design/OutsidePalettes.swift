import SwiftUI

struct OutsidePalette: Equatable {
    var ground: Color
    var ground2: Color
    var card: Color
    var cardDeep: Color
    var line: Color
    var lineStrong: Color
    var divider: Color
    var hairline: Color
    var ink: Color
    var inkSoft: Color
    var inkFaint: Color
    var inkDim: Color
    var accent: Color
    var accent2: Color
    var onAccent: Color
    var gain: Color
    var loss: Color
    var caution: Color
    var isLight: Bool = false
    var raised: Color? = nil

    var page: Color { ground }
    var surface: Color { card }
    var surfaceRaised: Color { raised ?? card }
    var inset: Color { ink.opacity(0.05) }
    var accentInk: Color { onAccent }
    var warn: Color { caution }
    var alert: Color { Theme.alert }
    var focus: Color { accent }
    var scrim: Color { Color.black.opacity(isLight ? 0.35 : 0.55) }

    var accentWash: Color { accent.opacity(0.14) }
    var accentSelected: Color { accent.opacity(0.14) }
    var accent2Wash: Color { accent2.opacity(0.14) }

    func change(_ v: Double) -> Color { v > 0.0000001 ? gain : v < -0.0000001 ? loss : inkSoft }

    static let game = OutsidePalette(
        ground: Theme.page, ground2: MB.groundDeep, card: MB.cardTop, cardDeep: MB.cardBottom,
        line: Theme.line, lineStrong: Theme.lineStrong, divider: Theme.line, hairline: Theme.line,
        ink: Theme.ink, inkSoft: Theme.inkSoft, inkFaint: Theme.inkFaint, inkDim: Theme.inkFaint,
        accent: Theme.accent, accent2: MB.brassHi, onAccent: Theme.accentInk, gain: Theme.gain, loss: Theme.loss, caution: Theme.warn,
        raised: Theme.surfaceRaised)

    static let news = OutsidePalette(
        ground: Color(hex: 0xF1EBDC), ground2: Color(hex: 0xE6DEC9), card: Color(hex: 0xF8F4E8), cardDeep: Color(hex: 0xE8DFCA),
        line: Color(hex: 0xCDC2A8), lineStrong: Color(hex: 0x8C826C), divider: Color(hex: 0xD6CCB4), hairline: Color(hex: 0xD6CCB4),
        ink: Color(hex: 0x1C1A17), inkSoft: Color(hex: 0x433E35), inkFaint: Color(hex: 0x645D4E), inkDim: Color(hex: 0x6F6858),
        accent: Color(hex: 0x9A3B32), accent2: Color(hex: 0x9A3B32), onAccent: Color(hex: 0xF8F4E8),
        gain: Color(hex: 0x2F6B45), loss: Color(hex: 0x9A3B32), caution: Color(hex: 0x86601E), isLight: true)

    static let forest = OutsidePalette(
        ground: Color(hex: 0x0D1F1A), ground2: Color(hex: 0x08140F), card: Color(hex: 0x132A22), cardDeep: Color(hex: 0x0F221B),
        line: Color(hex: 0x24433A), lineStrong: Color(hex: 0x3E5F52), divider: Color(hex: 0x1F3B31), hairline: Color(hex: 0x1A332A),
        ink: Color(hex: 0xF0EADA), inkSoft: Color(hex: 0xBAC2B4), inkFaint: Color(hex: 0x96A397), inkDim: Color(hex: 0x7C8A7F),
        accent: Color(hex: 0xD1B27A), accent2: Color(hex: 0xE3C98F), onAccent: Color(hex: 0x0D1F1A),
        gain: Color(hex: 0x86CFA0), loss: Color(hex: 0xE5907D), caution: Color(hex: 0xE0B46A))

    static let accounting = OutsidePalette(
        ground: Color(hex: 0xF2EDE0), ground2: Color(hex: 0xE9E2D0), card: Color(hex: 0xFBF8EF), cardDeep: Color(hex: 0xEDE6D3),
        line: Color(hex: 0xDDD4BD), lineStrong: Color(hex: 0xB9AD8F), divider: Color(hex: 0xE4DCC8), hairline: Color(hex: 0xE4DCC8),
        ink: Color(hex: 0x16241F), inkSoft: Color(hex: 0x44524B), inkFaint: Color(hex: 0x65706A), inkDim: Color(hex: 0x8A9189),
        accent: Color(hex: 0x1F4A3A), accent2: Color(hex: 0xA9812F), onAccent: Color(hex: 0xF7F2E4),
        gain: Color(hex: 0x2B7A4B), loss: Color(hex: 0xAE3F2B), caution: Color(hex: 0x8F6410), isLight: true)

    static let bank = accounting

    static let inbox = OutsidePalette(
        ground: Color(hex: 0x0F1618), ground2: Color(hex: 0x0A1012), card: Color(hex: 0x1A2528), cardDeep: Color(hex: 0x141D20),
        line: Color(hex: 0x26343A), lineStrong: Color(hex: 0x3A4D55), divider: Color(hex: 0x202D32), hairline: Color(hex: 0x1B282C),
        ink: Color(hex: 0xE8EEEF), inkSoft: Color(hex: 0xAEBDC1), inkFaint: Color(hex: 0x8DA0A6), inkDim: Color(hex: 0x738489),
        accent: Color(hex: 0x7DB89A), accent2: Color(hex: 0x7FA6C4), onAccent: Color(hex: 0x0A1214),
        gain: Color(hex: 0x84C7A3), loss: Color(hex: 0xE59A88), caution: Color(hex: 0xDDB872))
}

private struct OutsidePaletteKey: EnvironmentKey { static let defaultValue: OutsidePalette = .game }
extension EnvironmentValues {
    var outsidePalette: OutsidePalette {
        get { self[OutsidePaletteKey.self] }
        set { self[OutsidePaletteKey.self] = newValue }
    }
}
