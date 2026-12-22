import SwiftUI

extension MB {
    static let phoneGround = Color(hex: 0x071417)
    static let phoneGroundSecond = Color(hex: 0x101E25)
    static let phoneSurface = Color(hex: 0x182830)
    static let phoneBorder = Color(hex: 0xFFFFFF, opacity: 0.13)
    static let phoneInk = Color(hex: 0xF3F2ED)
    static let phoneInkSoft = Color(hex: 0xA6B0B5)
    static let phoneWell = Color(hex: 0xFFFFFF, opacity: 0.05)
    static let phoneHair = Color(hex: 0xFFFFFF, opacity: 0.08)
    static let phoneTrack = Color(hex: 0xFFFFFF, opacity: 0.10)
}

enum MBPhoneGlass {
    static let surface = 0.72
    static let pressed = 0.85
    static let iconWell = 0.12
    static let selected = 0.18
    static let topGlow = 0.20
    static let tileGlow = 0.28
    static let chartFill = 0.10
    static let cross = 0.35
    static let shadow = 0.28
    static let shadowRadius: CGFloat = 14
    static let shadowDrop: CGFloat = 12
    static let cardRadius: CGFloat = 22
    static let controlRadius: CGFloat = 18
    static let buttonRadius: CGFloat = 16
    static let segmentRadius: CGFloat = 14
    static let iconWellRadius: CGFloat = 12
    static let iconWellSize: CGFloat = 36
    static let shortcutSize: CGFloat = 52
    static let tileHeight: CGFloat = 112
    static let barHeight: CGFloat = 6
    static let stepDot: CGFloat = 20
    static let stepHeight: CGFloat = 40
    static let trackLine: CGFloat = 2
    static let largeButtonHeight: CGFloat = 50
    static let photoRadius: CGFloat = 20
    static let widePhotoRadius: CGFloat = 26
    static let gridPhotoRatio: CGFloat = 1.3
    static let widePhotoRatio: CGFloat = 1.69
    static let chipHeight: CGFloat = 36
    static let searchHeight: CGFloat = 48
    static let tagSurface = 0.85
}

struct MBPalette: Equatable, Sendable {
    let isPhone: Bool

    static let game = MBPalette(isPhone: false)
    static let phone = MBPalette(isPhone: true)

    var ground: Color { isPhone ? MB.phoneGround : MB.ground }
    var well: Color { isPhone ? MB.phoneWell : MB.well }
    var hair: Color { isPhone ? MB.phoneHair : MB.hair }
    var track: Color { isPhone ? MB.phoneTrack : MB.hair }
    var surface: Color { MB.phoneSurface.opacity(MBPhoneGlass.surface) }

    func ink(_ color: Color, _ accent: MBAccent) -> Color {
        guard isPhone else { return color }
        if color == MB.ink || color == MB.inkBright { return MB.phoneInk }
        if color == MB.inkSoft || color == MB.inkFaint { return MB.phoneInkSoft }
        if color == MB.brass || color == MB.brassHi || color == MB.litBrass || color == MB.brassPale { return accent.color }
        if color == MB.brassInk { return accent.ink }
        if color == MB.well { return MB.phoneWell }
        if color == MB.hair { return MB.phoneHair }
        return color
    }
}

private struct MBPaletteKey: EnvironmentKey { static let defaultValue = MBPalette.game }

extension EnvironmentValues {
    var mbPalette: MBPalette {
        get { self[MBPaletteKey.self] }
        set { self[MBPaletteKey.self] = newValue }
    }
}

extension View {
    func mbPhoneStyle(_ accent: MBAccent?) -> some View {
        transformEnvironment(\.mbPalette) { (palette: inout MBPalette) in if accent != nil { palette = .phone } }
            .transformEnvironment(\.mbAccent) { (current: inout MBAccent) in if let accent { current = accent } }
            .transformEnvironment(\.mbPaper) { (paper: inout Bool) in if accent != nil { paper = false } }
    }
}
