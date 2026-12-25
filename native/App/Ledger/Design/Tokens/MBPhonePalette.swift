import SwiftUI

enum MBPhoneGlass {
    static let pressed = 0.85
    static let iconWell = 0.12
    static let selected = 0.18
    static let topGlow = 0.20
    static let chartFill = 0.10
    static let cross = 0.35
    static let shadowRadius: CGFloat = 14
    static let shadowDrop: CGFloat = 12
    static let iconWellRadius: CGFloat = 12
    static let iconWellSize: CGFloat = 32
    static let shortcutSize: CGFloat = 46
    static let barHeight: CGFloat = 6
    static let stepDot: CGFloat = 20
    static let stepHeight: CGFloat = 40
    static let trackLine: CGFloat = 2
    static let largeButtonHeight: CGFloat = 44
    static let gridPhotoRatio: CGFloat = 1.3
    static let widePhotoRatio: CGFloat = 1.69
    static let chipHeight: CGFloat = 32
    static let searchHeight: CGFloat = 44
    static let tagSurface = 0.85
}

struct MBPalette: Equatable, Sendable {
    let isPhone: Bool
    let look: MBAppLook
    var player: PlayerLook? = nil

    static func dressed(_ player: PlayerLook) -> MBPalette { MBPalette(isPhone: false, look: .phoneHome, player: player) }

    static let game = MBPalette(isPhone: false, look: .phoneHome)
    static let phone = MBPalette.inside(.phoneHome)

    static func inside(_ look: MBAppLook) -> MBPalette { MBPalette(isPhone: true, look: look) }

    var ground: Color { player?.solid ?? (isPhone ? look.ground : MB.ground) }
    var well: Color { player?.tile ?? (isPhone ? look.well : MB.well) }
    var hair: Color { player?.line ?? (isPhone ? look.hair : MB.hair) }
    var edge: Color { player?.line ?? (isPhone ? look.edge : MB.hair) }
    var track: Color { player?.line ?? (isPhone ? look.track : MB.hair) }
    var surface: Color { player?.tile ?? look.surface }
    var fonts: MBLookFonts { isPhone ? look.fonts : MBLookFonts(.game) }
    var popupFill: Color { isPhone ? look.raised : (player?.solid ?? MB.cardBottom) }

    func ink(_ color: Color, _ accent: MBAccent) -> Color {
        if let player { return Self.ink(color, on: player) }
        guard isPhone else { return color }
        if color == MB.ink || color == MB.inkBright || color == MB.alarmInk { return look.ink }
        if color == MB.inkSoft || color == MB.inkFaint { return look.inkSoft }
        if color == MB.brass || color == MB.brassHi || color == MB.litBrass || color == MB.brassPale || color == MB.info { return accent.color }
        if color == MB.brassInk { return accent.ink }
        if color == MB.gain { return look.gain }
        if color == MB.loss { return look.loss }
        if color == MB.caution { return look.warn }
        return surfaceInk(color)
    }

    func onPage(_ color: Color) -> Color {
        guard let player else { return color }
        return Self.ink(color, on: player)
    }

    private static func ink(_ color: Color, on player: PlayerLook) -> Color {
        if color == MB.ink || color == MB.inkBright || color == MB.alarmInk { return player.ink }
        if color == MB.inkSoft || color == MB.inkFaint { return player.soft }
        if color == MB.brass || color == MB.brassHi || color == MB.litBrass || color == MB.brassPale { return player.accent }
        if color == MB.info { return player.second }
        if color == MB.series4 { return player.chart[2] }
        if color == MB.series5 { return player.chart[3] }
        if color == MB.brassSpark || color == MB.brassLo { return player.accent }
        if color == MB.brassDimTop { return player.accent.opacity(0.45) }
        if color == MB.onGoldTop { return player.solid }
        if color == MB.brassInk { return player.buttonInk }
        if color == MB.gain { return player.gain }
        if color == MB.loss { return player.loss }
        if color == MB.buttonTint || color == MB.buttonTintSoft || color == MB.brassWash || color == MB.selectedTop { return player.accent.opacity(0.14) }
        if color == MB.brassWashEdge || color == MB.selectedEdge { return player.accent.opacity(0.5) }
        if color == MB.hair || color == MB.hairFaint || color == MB.hairStrong || color == MB.cardHair { return player.line }
        if color == MB.well || color == MB.chromeTop || color == MB.pillTop || color == MB.cardTop || color == MB.cardBottom || color == MB.cardFill { return player.tile }
        if color == MB.ground || color == MB.groundDeep { return player.solid }
        return color
    }

    private func surfaceInk(_ color: Color) -> Color {
        if color == MB.gainInk || color == MB.lossInk || color == MB.cautionInk { return look.ground }
        if color == MB.well { return look.well }
        if color == MB.hair || color == MB.hairFaint || color == MB.cardHair { return look.hair }
        if color == MB.hairStrong || color == MB.brassWashEdge || color == MB.selectedEdge { return look.edge }
        if color == MB.selectedTop || color == MB.brassWash { return look.selected }
        if color == MB.chromeTop || color == MB.pillTop { return look.raised }
        if color == MB.ground || color == MB.groundDeep { return look.ground }
        if color == MB.cardTop || color == MB.cardBottom || color == MB.cardFill { return look.surface }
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

struct MBInk: ShapeStyle {
    let color: Color

    init(_ color: Color) { self.color = color }

    func resolve(in environment: EnvironmentValues) -> Color {
        environment.mbPalette.ink(color, environment.mbAccent)
    }
}

struct MBPageInk: ShapeStyle {
    let color: Color

    init(_ color: Color) { self.color = color }

    func resolve(in environment: EnvironmentValues) -> Color {
        environment.mbPalette.onPage(color)
    }
}

private struct MBSheetLookKey: EnvironmentKey { static let defaultValue: PlayerLook? = nil }

extension EnvironmentValues {
    var mbSheetLook: PlayerLook? {
        get { self[MBSheetLookKey.self] }
        set { self[MBSheetLookKey.self] = newValue }
    }
}

enum MBPopupLook: Equatable, Sendable {
    case app(MBAppLook)
    case player(PlayerLook)

    var phone: MBAppLook? {
        if case .app(let look) = self { return look }
        return nil
    }

    var player: PlayerLook? {
        if case .player(let look) = self { return look }
        return nil
    }

    static func resolve(palette: MBPalette, sheet: PlayerLook?, place: MBPopupLook?) -> MBPopupLook? {
        if palette.isPhone { return .app(palette.look) }
        if let dressed = palette.player { return .player(dressed) }
        return place ?? sheet.map { (look: PlayerLook) -> MBPopupLook in .player(look) }
    }

    static func place(tab: AppTab, path: [NavRoute], company: (Int) -> MBAppLook?) -> MBPopupLook? {
        if let id = path.last?.coloursOf, let look = company(id) { return .app(look) }
        if let look = PageChrome.look(path) { return .app(look) }
        switch tab {
        case .phone: return .app(.phoneHome)
        case .build: return .app(.land)
        case .company, .group, .custom: return nil
        }
    }
}

private struct MBPlaceLookKey: EnvironmentKey { static let defaultValue: MBPopupLook? = nil }

extension EnvironmentValues {
    var mbPlaceLook: MBPopupLook? {
        get { self[MBPlaceLookKey.self] }
        set { self[MBPlaceLookKey.self] = newValue }
    }
}

private struct MBPopupDressed: ViewModifier {
    @Environment(\.mbPalette) private var palette
    @Environment(\.mbSheetLook) private var sheetLook
    @Environment(\.mbPlaceLook) private var place

    func body(content: Content) -> some View {
        let found: MBPopupLook = MBPopupLook.resolve(palette: palette, sheet: sheetLook, place: place)
            ?? .player(PlayerLook.forBackground(id: PlayerLook.equippedBackgroundID()))
        return content
            .mbPlayerStyle(found.player)
            .mbPhoneStyle(found.phone)
    }
}

private struct MBPlayerStyle: ViewModifier {
    let look: PlayerLook?

    @ViewBuilder func body(content: Content) -> some View {
        if let look {
            content
                .environment(\.mbPalette, MBPalette.dressed(look))
                .environment(\.mbPaper, false)
                .environment(\.colorScheme, look.scheme)
                .foregroundStyle(look.ink)
                .tint(look.accent)
        } else {
            content
        }
    }
}

struct MBEdge: ShapeStyle {
    let game: LinearGradient

    init(_ game: LinearGradient) { self.game = game }

    func resolve(in environment: EnvironmentValues) -> AnyShapeStyle {
        environment.mbPalette.isPhone ? AnyShapeStyle(environment.mbPalette.edge) : AnyShapeStyle(game)
    }
}

private struct MBPhoneStyle: ViewModifier {
    let look: MBAppLook?

    @ViewBuilder func body(content: Content) -> some View {
        if let look {
            content
                .environment(\.mbPalette, MBPalette.inside(look))
                .environment(\.mbAccent, look.accentPair)
                .environment(\.mbPaper, false)
                .environment(\.colorScheme, look.isLight ? ColorScheme.light : ColorScheme.dark)
                .foregroundStyle(look.ink)
                .tint(look.accent)
        } else {
            content
        }
    }
}

private struct MBOverPicture: ViewModifier {
    let active: Bool
    @Environment(\.mbPalette) private var palette
    @Environment(\.mbAccent) private var accent
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View {
        let dark: Bool = active && palette.isPhone
        return content
            .environment(\.mbPalette, dark ? MBPalette.inside(palette.look.overPicture) : palette)
            .environment(\.mbAccent, dark ? MBAccent.brass : accent)
            .environment(\.colorScheme, dark ? ColorScheme.dark : scheme)
    }
}

private struct MBPageLook: ViewModifier {
    let look: MBAppLook?
    @Environment(\.mbPalette) private var palette
    @Environment(\.mbAccent) private var accent
    @Environment(\.mbPaper) private var paper
    @Environment(\.mbPlaceGround) private var place

    func body(content: Content) -> some View {
        content
            .environment(\.mbPlaceGround, look.map { (l: MBAppLook) -> MBPlaceGround in MBPlaceGround.plain(l.ground) } ?? place)
            .environment(\.mbPalette, look.map { (l: MBAppLook) -> MBPalette in MBPalette.inside(l) } ?? palette)
            .environment(\.mbAccent, look?.accentPair ?? accent)
            .environment(\.mbPaper, look == nil && paper)
    }
}

extension View {
    func mbPageLook(_ look: MBAppLook?) -> some View { modifier(MBPageLook(look: look)) }

    func mbPhoneStyle(_ look: MBAppLook?) -> some View { modifier(MBPhoneStyle(look: look)) }

    func mbPlayerStyle(_ look: PlayerLook?) -> some View { modifier(MBPlayerStyle(look: look)) }

    func mbPopupDressed() -> some View { modifier(MBPopupDressed()) }

    func mbOverPicture(_ active: Bool = true) -> some View { modifier(MBOverPicture(active: active)) }
}
