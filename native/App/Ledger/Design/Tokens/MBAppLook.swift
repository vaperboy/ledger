import SwiftUI
import Simulation

struct MBLookRadii: Equatable, Sendable {
    var card: CGFloat
    var control: CGFloat
    var button: CGFloat
    var segment: CGFloat
    var photo: CGFloat
}

struct MBAppLook: Equatable, Sendable {
    var id: String
    var isLight: Bool
    var ground: Color
    var surface: Color
    var raised: Color
    var well: Color
    var hair: Color
    var edge: Color
    var track: Color
    var ink: Color
    var inkSoft: Color
    var accent: Color
    var onAccent: Color
    var gain: Color
    var loss: Color
    var warn: Color
    var barTint: Color
    var selected: Color
    var radii: MBLookRadii
    var shadow: Double
    var bordered: Bool
    var fonts: MBLookFonts
    var picture: String? = nil
    var glows = false

    var accentPair: MBAccent { MBAccent(color: accent, ink: onAccent, light: accent) }

    var overPicture: MBAppLook {
        var look: MBAppLook = .phoneHome
        look.fonts = fonts
        look.radii = radii
        return look
    }

    static let phoneHome = MBAppLook(
        id: "phoneHome", isLight: false,
        ground: Color(hex: 0x071417), surface: Color(hex: 0x182830, opacity: 0.72), raised: Color(hex: 0x101E25), well: Color(hex: 0xFFFFFF, opacity: 0.05),
        hair: Color(hex: 0xFFFFFF, opacity: 0.08), edge: Color(hex: 0xFFFFFF, opacity: 0.13), track: Color(hex: 0xFFFFFF, opacity: 0.10),
        ink: Color(hex: 0xF3F2ED), inkSoft: Color(hex: 0xA6B0B5), accent: Color(hex: 0xA6B0B5), onAccent: Color(hex: 0x071417),
        gain: Color(hex: 0x5AD79B), loss: Color(hex: 0xF28D7C), warn: Color(hex: 0xF3B562), barTint: Color(hex: 0xF0D49A),
        selected: Color(hex: 0xA6B0B5, opacity: 0.18),
        radii: MBLookRadii(card: 18, control: 18, button: 16, segment: 14, photo: 16), shadow: 0.28, bordered: true,
        fonts: MBLookFonts(.game), picture: "ground.home", glows: true)

    static let goals: MBAppLook = {
        var look: MBAppLook = .phoneHome
        look.id = "goals"
        look.accent = Color(hex: 0xE6C78B)
        look.selected = Color(hex: 0xE6C78B, opacity: 0.18)
        look.picture = "ground.goals"
        return look
    }()

    static let bank = MBAppLook(
        id: "bank", isLight: false,
        ground: Color(hex: 0x0E1B33), surface: Color(hex: 0x1B2D50), raised: Color(hex: 0x14243F), well: Color(hex: 0x1F3356),
        hair: Color(hex: 0x2A3D63), edge: Color(hex: 0x41557F), track: Color(hex: 0x33476C),
        ink: Color(hex: 0xFFFFFF), inkSoft: Color(hex: 0xB8C4DC), accent: Color(hex: 0x9CC2FF), onAccent: Color(hex: 0x0E1B33),
        gain: Color(hex: 0x8FE0B4), loss: Color(hex: 0xFFA99C), warn: Color(hex: 0xFFD58A), barTint: Color(hex: 0x9CC2FF),
        selected: Color(hex: 0x9CC2FF, opacity: 0.18),
        radii: MBLookRadii(card: 18, control: 16, button: 22, segment: 14, photo: 16), shadow: 0, bordered: false,
        fonts: MBLookFonts(.schibsted))

    static let atlas = MBAppLook(
        id: "atlas", isLight: true,
        ground: Color(hex: 0xEDF3FC), surface: Color(hex: 0xFFFFFF), raised: Color(hex: 0xEDF3FC), well: Color(hex: 0xE0E9F8),
        hair: Color(hex: 0xD5E0F0), edge: Color(hex: 0xA9C0EC), track: Color(hex: 0xD5E0F0),
        ink: Color(hex: 0x10244E), inkSoft: Color(hex: 0x48597A), accent: Color(hex: 0x1E57CF), onAccent: Color(hex: 0xFFFFFF),
        gain: Color(hex: 0x156641), loss: Color(hex: 0xB3261E), warn: Color(hex: 0x855000), barTint: Color(hex: 0x9DBDFF),
        selected: Color(hex: 0xFFFFFF),
        radii: MBLookRadii(card: 18, control: 14, button: 22, segment: 14, photo: 14), shadow: 0, bordered: false,
        fonts: MBLookFonts(.figtree))

    static let market = MBAppLook(
        id: "market", isLight: false,
        ground: Color(hex: 0x0A0C0E), surface: Color(hex: 0x15181C), raised: Color(hex: 0x101316), well: Color(hex: 0x1C2025),
        hair: Color(hex: 0x22262B), edge: Color(hex: 0x2A2F36), track: Color(hex: 0x2A2F36),
        ink: Color(hex: 0xE8EBEE), inkSoft: Color(hex: 0xA0A8B2), accent: Color(hex: 0x36E08F), onAccent: Color(hex: 0x06150D),
        gain: Color(hex: 0x36E08F), loss: Color(hex: 0xFF7A6B), warn: Color(hex: 0xF3B562), barTint: Color(hex: 0x36E08F),
        selected: Color(hex: 0x36E08F, opacity: 0.18),
        radii: MBLookRadii(card: 6, control: 6, button: 6, segment: 6, photo: 6), shadow: 0, bordered: false,
        fonts: MBLookFonts(title: .plexSans, body: .plexSans, figure: .plexMono))

    static let luxury = MBAppLook(
        id: "luxury", isLight: false,
        ground: Color(hex: 0x0B0A09), surface: Color(hex: 0x161412), raised: Color(hex: 0x121110), well: Color(hex: 0x1C1A17),
        hair: Color(hex: 0x2A2621), edge: Color(hex: 0x6E6248), track: Color(hex: 0x2A2621),
        ink: Color(hex: 0xF6F1E7), inkSoft: Color(hex: 0xBDB5A6), accent: Color(hex: 0xD9C08C), onAccent: Color(hex: 0x0B0A09),
        gain: Color(hex: 0x8FD3A6), loss: Color(hex: 0xF29A8C), warn: Color(hex: 0xE5B565), barTint: Color(hex: 0xE5CD9A),
        selected: Color(hex: 0xD9C08C, opacity: 0.18),
        radii: MBLookRadii(card: 0, control: 0, button: 0, segment: 0, photo: 0), shadow: 0, bordered: true,
        fonts: MBLookFonts(title: .bodoni, body: .jost, figure: .jost))

    static let marketplace = MBAppLook(
        id: "marketplace", isLight: true,
        ground: Color(hex: 0xF2F6F3), surface: Color(hex: 0xFFFFFF), raised: Color(hex: 0xF2F6F3), well: Color(hex: 0xE3EAE5),
        hair: Color(hex: 0xDDE6DF), edge: Color(hex: 0xD0DBD3), track: Color(hex: 0xD0DBD3),
        ink: Color(hex: 0x16241C), inkSoft: Color(hex: 0x4C5B53), accent: Color(hex: 0x1E6B45), onAccent: Color(hex: 0xFFFFFF),
        gain: Color(hex: 0x156641), loss: Color(hex: 0xB3261E), warn: Color(hex: 0x855000), barTint: Color(hex: 0x8FC9A8),
        selected: Color(hex: 0xFFFFFF),
        radii: MBLookRadii(card: 14, control: 14, button: 14, segment: 11, photo: 14), shadow: 0, bordered: false,
        fonts: MBLookFonts(title: .sourceSerif, body: .system, figure: .system))

    static let airStay = MBAppLook(
        id: "airStay", isLight: true,
        ground: Color(hex: 0xFFFFFF), surface: Color(hex: 0xFFFFFF), raised: Color(hex: 0xFFFFFF), well: Color(hex: 0xF6F2EF),
        hair: Color(hex: 0xEBE5E0), edge: Color(hex: 0xE4DCD6), track: Color(hex: 0xEBE5E0),
        ink: Color(hex: 0x241F1E), inkSoft: Color(hex: 0x6D6661), accent: Color(hex: 0xC22F42), onAccent: Color(hex: 0xFFFFFF),
        gain: Color(hex: 0x156641), loss: Color(hex: 0xB3261E), warn: Color(hex: 0x855000), barTint: Color(hex: 0xFF9AA6),
        selected: Color(hex: 0xFFFFFF),
        radii: MBLookRadii(card: 18, control: 22, button: 24, segment: 20, photo: 16), shadow: 0.12, bordered: true,
        fonts: MBLookFonts(.game))

    static let plotDay = MBAppLook(
        id: "plotDay", isLight: true,
        ground: Color(hex: 0xFAF8F0), surface: Color(hex: 0xFFFFFF), raised: Color(hex: 0xFFFFFF), well: Color(hex: 0xF0EDE2),
        hair: Color(hex: 0xE4E0D2), edge: Color(hex: 0xD3CEBC), track: Color(hex: 0xE4E0D2),
        ink: Color(hex: 0x12211A), inkSoft: Color(hex: 0x4A584F), accent: Color(hex: 0x18603C), onAccent: Color(hex: 0xFFFFFF),
        gain: Color(hex: 0x156641), loss: Color(hex: 0xA8261C), warn: Color(hex: 0x855300), barTint: Color(hex: 0xF2C458),
        selected: Color(hex: 0xDCE8D2),
        radii: MBLookRadii(card: 18, control: 18, button: 25, segment: 14, photo: 16), shadow: 0, bordered: false,
        fonts: MBLookFonts(.game))

    static let plotNight = MBAppLook(
        id: "plotNight", isLight: false,
        ground: Color(hex: 0x1C2A28), surface: Color(hex: 0xFFFFFF, opacity: 0.09), raised: Color(hex: 0x26332F), well: Color(hex: 0xFFFFFF, opacity: 0.08),
        hair: Color(hex: 0xFFFFFF, opacity: 0.11), edge: Color(hex: 0xFFFFFF, opacity: 0.16), track: Color(hex: 0xFFFFFF, opacity: 0.13),
        ink: Color(hex: 0xFFFFFF), inkSoft: Color(hex: 0xBCD0C8), accent: Color(hex: 0x7DE8B8), onAccent: Color(hex: 0x0F231C),
        gain: Color(hex: 0x7FE0A8), loss: Color(hex: 0xFFB3A8), warn: Color(hex: 0xFFD58A), barTint: Color(hex: 0x7DE8B8),
        selected: Color(hex: 0x7DE8B8, opacity: 0.15),
        radii: MBLookRadii(card: 18, control: 18, button: 25, segment: 14, photo: 16), shadow: 0, bordered: false,
        fonts: MBLookFonts(.game))

    static let land = MBAppLook(
        id: "land", isLight: true,
        ground: Color(hex: 0xEEF2EA), surface: Color(hex: 0xFFFFFF), raised: Color(hex: 0xF7FAF5), well: Color(hex: 0xE3EADF),
        hair: Color(hex: 0xDCE4D7), edge: Color(hex: 0xC3D0BE), track: Color(hex: 0xD5DFD0),
        ink: Color(hex: 0x17261D), inkSoft: Color(hex: 0x4C5F53), accent: Color(hex: 0x1C5C3C), onAccent: Color(hex: 0xFFFFFF),
        gain: Color(hex: 0x1C5C3C), loss: Color(hex: 0xA8261C), warn: Color(hex: 0x855300), barTint: Color(hex: 0x8FD3A9),
        selected: Color(hex: 0xDCE8D2),
        radii: MBLookRadii(card: 18, control: 12, button: 12, segment: 10, photo: 12), shadow: 0.14, bordered: false,
        fonts: MBLookFonts(.overpass))

    static func place(at time: Date = Date()) -> MBAppLook { DayLight.isDay(time) ? .plotDay : .plotNight }

    static let contractPaper = MBAppLook(
        id: "contractPaper", isLight: true,
        ground: Color(hex: 0xFFFFFF), surface: Color(hex: 0xFFFFFF), raised: Color(hex: 0xFFFFFF), well: Color(hex: 0xF3F5F9),
        hair: Color(hex: 0x9AA0A6), edge: Color(hex: 0xC5CCD8), track: Color(hex: 0xE9ECF1),
        ink: Color(hex: 0x1A1D21), inkSoft: Color(hex: 0x4A5058), accent: Color(hex: 0x17305E), onAccent: Color(hex: 0xFFFFFF),
        gain: Color(hex: 0x156641), loss: Color(hex: 0xA8261C), warn: Color(hex: 0x7A4A00), barTint: Color(hex: 0xA9C6FF),
        selected: Color(hex: 0xE9ECF1),
        radii: MBLookRadii(card: 3, control: 10, button: 27, segment: 8, photo: 8), shadow: 0.4, bordered: false,
        fonts: MBLookFonts(title: .sourceSerif, body: .system, figure: .sourceSerif))

    static let rankings = MBAppLook(
        id: "rankings", isLight: true,
        ground: Color(hex: 0xFFD21F), surface: Color(hex: 0xFFDF5E), raised: Color(hex: 0xFFD21F), well: Color(hex: 0xF5C70F),
        hair: Color(hex: 0xDDB000), edge: Color(hex: 0x14130F), track: Color(hex: 0xE0B400),
        ink: Color(hex: 0x14130F), inkSoft: Color(hex: 0x3F3A22), accent: Color(hex: 0x14130F), onAccent: Color(hex: 0xFFD21F),
        gain: Color(hex: 0x0D5231), loss: Color(hex: 0x8C1C14), warn: Color(hex: 0x633C00), barTint: Color(hex: 0xFFD21F),
        selected: Color(hex: 0xFFF0B0),
        radii: MBLookRadii(card: 0, control: 0, button: 0, segment: 0, photo: 0), shadow: 0, bordered: false,
        fonts: MBLookFonts(title: .barlow, body: .system, figure: .barlow))

    static let reviews = MBAppLook(
        id: "reviews", isLight: true,
        ground: Color(hex: 0xFFD21F), surface: Color(hex: 0xFFDF5E), raised: Color(hex: 0xFFD21F), well: Color(hex: 0xF5C70F),
        hair: Color(hex: 0xDDB000), edge: Color(hex: 0x14130F), track: Color(hex: 0xE0B400),
        ink: Color(hex: 0x14130F), inkSoft: Color(hex: 0x3F3A22), accent: Color(hex: 0x17130A), onAccent: Color(hex: 0xFFD21F),
        gain: Color(hex: 0x0D5231), loss: Color(hex: 0x8C1C14), warn: Color(hex: 0x633C00), barTint: Color(hex: 0xFFD21F),
        selected: Color(hex: 0xFFF0B0),
        radii: MBLookRadii(card: 0, control: 22, button: 22, segment: 0, photo: 0), shadow: 0, bordered: false,
        fonts: MBLookFonts(title: .barlow, body: .system, figure: .barlow))

    static let inbox = MBAppLook(
        id: "inbox", isLight: true,
        ground: Color(hex: 0xFFFFFF), surface: Color(hex: 0xF2F2F4), raised: Color(hex: 0xFFFFFF), well: Color(hex: 0xF2F2F4),
        hair: Color(hex: 0xECECEF), edge: Color(hex: 0xE2E2E6), track: Color(hex: 0xE6E6EA),
        ink: Color(hex: 0x1A1A1E), inkSoft: Color(hex: 0x62626A), accent: Color(hex: 0xAE3A0A), onAccent: Color(hex: 0xFFFFFF),
        gain: Color(hex: 0x156641), loss: Color(hex: 0xB3261E), warn: Color(hex: 0x855000), barTint: Color(hex: 0xFF9A66),
        selected: Color(hex: 0xFFFFFF),
        radii: MBLookRadii(card: 18, control: 22, button: 22, segment: 18, photo: 16), shadow: 0, bordered: false,
        fonts: MBLookFonts(.system))

    static let profile = MBAppLook(
        id: "profile", isLight: false,
        ground: Color(hex: 0x0B0F18), surface: Color(hex: 0x161C2A), raised: Color(hex: 0x111622), well: Color(hex: 0x1F2638),
        hair: Color(hex: 0x2A3246), edge: Color(hex: 0x3B455E), track: Color(hex: 0x2A3246),
        ink: Color(hex: 0xFFFFFF), inkSoft: Color(hex: 0xC2C8D6), accent: Color(hex: 0xF2C14E), onAccent: Color(hex: 0x1B1304),
        gain: Color(hex: 0xA8EBC2), loss: Color(hex: 0xFFB3A8), warn: Color(hex: 0xFFD58A), barTint: Color(hex: 0xF2C14E),
        selected: Color(hex: 0x2A3246),
        radii: MBLookRadii(card: 18, control: 22, button: 26, segment: 14, photo: 16), shadow: 0, bordered: false,
        fonts: MBLookFonts(title: .game, body: .game, figure: .game))

    static let settings = MBAppLook(
        id: "settings", isLight: true,
        ground: Color(hex: 0xF2F2F6), surface: Color(hex: 0xFFFFFF), raised: Color(hex: 0xF2F2F6), well: Color(hex: 0xE8E8EE),
        hair: Color(hex: 0xE4E4E9), edge: Color(hex: 0xDCDCE2), track: Color(hex: 0xDCDCE2),
        ink: Color(hex: 0x111111), inkSoft: Color(hex: 0x636368), accent: Color(hex: 0x225BB4), onAccent: Color(hex: 0xFFFFFF),
        gain: Color(hex: 0x156641), loss: Color(hex: 0xB3261E), warn: Color(hex: 0x855000), barTint: Color(hex: 0xA9C6FF),
        selected: Color(hex: 0xFFFFFF),
        radii: MBLookRadii(card: 14, control: 10, button: 12, segment: 9, photo: 14), shadow: 0, bordered: false,
        fonts: MBLookFonts(.system))

    static let admin = MBAppLook(
        id: "admin", isLight: false,
        ground: Color(hex: 0x111417), surface: Color(hex: 0x1A1E23), raised: Color(hex: 0x15191D), well: Color(hex: 0x20252B),
        hair: Color(hex: 0x2B3138), edge: Color(hex: 0x39414A), track: Color(hex: 0x39414A),
        ink: Color(hex: 0xECEFF2), inkSoft: Color(hex: 0x9AA3AD), accent: Color(hex: 0xFF6B2C), onAccent: Color(hex: 0x160700),
        gain: Color(hex: 0x46D17F), loss: Color(hex: 0xFF7A6B), warn: Color(hex: 0xF3B562), barTint: Color(hex: 0xFF9566),
        selected: Color(hex: 0xFF6B2C, opacity: 0.18),
        radii: MBLookRadii(card: 10, control: 8, button: 6, segment: 6, photo: 10), shadow: 0, bordered: false,
        fonts: MBLookFonts(.jetBrains))

    static let bankSheet = MBAppLook(
        id: "bankSheet", isLight: true,
        ground: Color(hex: 0xFFFFFF), surface: Color(hex: 0xFFFFFF), raised: Color(hex: 0xFFFFFF), well: Color(hex: 0xF1F4F9),
        hair: Color(hex: 0xE6EAF1), edge: Color(hex: 0xD5DCE8), track: Color(hex: 0xE6EAF1),
        ink: Color(hex: 0x0E1B33), inkSoft: Color(hex: 0x525D72), accent: Color(hex: 0x0E1B33), onAccent: Color(hex: 0xFFFFFF),
        gain: Color(hex: 0x146440), loss: Color(hex: 0xB3261E), warn: Color(hex: 0x7A4A00), barTint: Color(hex: 0x9CC2FF),
        selected: Color(hex: 0xFFFFFF),
        radii: MBLookRadii(card: 18, control: 16, button: 22, segment: 14, photo: 16), shadow: 0, bordered: false,
        fonts: MBLookFonts(.schibsted))

    static let city = MBAppLook(
        id: "city", isLight: false,
        ground: Color(hex: 0x101B32), surface: Color(hex: 0xFFFFFF, opacity: 0.09), raised: Color(hex: 0x1C2740), well: Color(hex: 0xFFFFFF, opacity: 0.08),
        hair: Color(hex: 0xFFFFFF, opacity: 0.11), edge: Color(hex: 0xFFFFFF, opacity: 0.16), track: Color(hex: 0xFFFFFF, opacity: 0.13),
        ink: Color(hex: 0xFFFFFF), inkSoft: Color(hex: 0xC5CBD8), accent: Color(hex: 0xA9C6FF), onAccent: Color(hex: 0x0F1C36),
        gain: Color(hex: 0x7FE0A8), loss: Color(hex: 0xFFB3A8), warn: Color(hex: 0xFFD58A), barTint: Color(hex: 0xA9C6FF),
        selected: Color(hex: 0xA9C6FF, opacity: 0.15),
        radii: MBLookRadii(card: 18, control: 18, button: 25, segment: 14, photo: 16), shadow: 0, bordered: false,
        fonts: MBLookFonts(.game))

    static let events: MBAppLook = {
        var look: MBAppLook = .city
        look.id = "events"
        look.ground = Color(hex: 0x2A170F)
        look.raised = Color(hex: 0x3A2418)
        look.inkSoft = Color(hex: 0xE6CFC0)
        look.accent = Color(hex: 0xFFC27A)
        look.onAccent = Color(hex: 0x2A170F)
        look.barTint = Color(hex: 0xFFC27A)
        look.selected = Color(hex: 0xFFC27A, opacity: 0.18)
        return look
    }()

    static let museum: MBAppLook = {
        var look: MBAppLook = .city
        look.id = "museum"
        look.ground = Color(hex: 0x33152A)
        look.raised = Color(hex: 0x45213A)
        look.inkSoft = Color(hex: 0xE3CBDB)
        look.accent = Color(hex: 0xE8C27C)
        look.onAccent = Color(hex: 0x2E1324)
        look.barTint = Color(hex: 0xE8C27C)
        look.selected = Color(hex: 0xE8C27C, opacity: 0.18)
        return look
    }()

    static let hiring: MBAppLook = {
        var look: MBAppLook = .city
        look.id = "hiring"
        look.ground = Color(hex: 0x2A1710)
        look.raised = Color(hex: 0x3A2319)
        look.inkSoft = Color(hex: 0xE5CCC0)
        look.accent = Color(hex: 0xFFB184)
        look.onAccent = Color(hex: 0x2A1710)
        look.barTint = Color(hex: 0xFFB184)
        look.selected = Color(hex: 0xFFB184, opacity: 0.18)
        return look
    }()

    static let bankNotice: MBAppLook = {
        var look: MBAppLook = .bankSheet
        look.id = "bankNotice"
        look.ground = Color(hex: 0xFFF3D6)
        look.surface = Color(hex: 0xFFF3D6)
        look.raised = Color(hex: 0xFFF3D6)
        look.well = Color(hex: 0xFBE9BC)
        look.hair = Color(hex: 0xEBD9A6)
        look.edge = Color(hex: 0xD9C384)
        look.inkSoft = Color(hex: 0x6B5316)
        look.warn = Color(hex: 0x6B5316)
        look.loss = Color(hex: 0xA52319)
        look.radii.card = 16
        return look
    }()

    static let atlasCover: MBAppLook = {
        var look: MBAppLook = .atlas
        look.id = "atlasCover"
        look.isLight = false
        look.ground = Color(hex: 0x1E57CF)
        look.surface = Color(hex: 0x1E57CF)
        look.raised = Color(hex: 0x1E57CF)
        look.well = Color(hex: 0x1A4DB8)
        look.hair = Color(hex: 0x5C89E8)
        look.edge = Color(hex: 0x8FB0F2)
        look.track = Color(hex: 0x5C89E8)
        look.ink = Color(hex: 0xFFFFFF)
        look.inkSoft = Color(hex: 0xE3ECFD)
        look.accent = Color(hex: 0xFFFFFF)
        look.onAccent = Color(hex: 0x1E57CF)
        look.gain = Color(hex: 0xD9FBE8)
        look.loss = Color(hex: 0xFFE3DF)
        look.warn = Color(hex: 0xFFEDC2)
        look.selected = Color(hex: 0x1A4DB8)
        return look
    }()

    static let inboxAsk: MBAppLook = {
        var look: MBAppLook = .inbox
        look.id = "inboxAsk"
        look.surface = Color(hex: 0xFFF1E8)
        look.well = Color(hex: 0xFFFFFF)
        look.hair = Color(hex: 0xF4DACA)
        look.edge = Color(hex: 0xEDCDB9)
        look.inkSoft = Color(hex: 0x6B4A3A)
        return look
    }()

    var panel: MBAppLook {
        if id == MBAppLook.profile.id { return .profile }
        var look: MBAppLook = self
        look.id = id + "Panel"
        look.isLight = false
        look.ground = ink
        look.surface = ink
        look.raised = ink
        look.well = onAccent.opacity(0.12)
        look.hair = onAccent.opacity(0.22)
        look.edge = onAccent.opacity(0.34)
        look.track = onAccent.opacity(0.22)
        look.ink = onAccent
        look.inkSoft = onAccent.opacity(0.82)
        look.accent = onAccent
        look.onAccent = ink
        look.selected = onAccent.opacity(0.18)
        look.gain = onAccent
        look.loss = onAccent
        look.warn = onAccent
        look.picture = nil
        look.glows = false
        return look
    }

    static let all: [MBAppLook] = [.phoneHome, .goals, .bank, .bankSheet, .bankNotice, .atlas, .atlasCover, .market, .luxury, .marketplace, .airStay, .rankings, .reviews, .inbox, .inboxAsk, .profile, .settings, .admin, .land, .contractPaper, .city, .events, .museum, .hiring]
}

extension PhoneApp {
    var look: MBAppLook {
        switch self {
        case .bank: return .bank
        case .atlas: return .atlas
        case .market: return .market
        case .luxury: return .luxury
        case .marketplace: return .marketplace
        case .airStay: return .airStay
        case .rankings: return .rankings
        case .reviews: return .reviews
        case .inbox: return .inbox
        case .profile: return .profile
        case .settings: return .settings
        case .admin: return .admin
        case .goals: return .goals
        }
    }
}
