import SwiftUI
import UIKit
import XCTest
@testable import Ledger

@MainActor
final class ContrastTests: XCTestCase {
    private struct RGBA {
        var r: Double
        var g: Double
        var b: Double
        var a: Double
    }

    private var style: UIUserInterfaceStyle = .dark

    private func components(_ color: Color) -> RGBA {
        var r: CGFloat = 0
        var g: CGFloat = 0
        var b: CGFloat = 0
        var a: CGFloat = 0
        UIColor(color).resolvedColor(with: UITraitCollection(userInterfaceStyle: style)).getRed(&r, green: &g, blue: &b, alpha: &a)
        return RGBA(r: Double(r), g: Double(g), b: Double(b), a: Double(a))
    }

    private func composite(_ top: RGBA, _ bottom: RGBA) -> RGBA {
        RGBA(r: top.r * top.a + bottom.r * (1 - top.a), g: top.g * top.a + bottom.g * (1 - top.a), b: top.b * top.a + bottom.b * (1 - top.a), a: 1)
    }

    private func linear(_ c: Double) -> Double {
        c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
    }

    private func luminance(_ c: RGBA) -> Double {
        0.2126 * linear(c.r) + 0.7152 * linear(c.g) + 0.0722 * linear(c.b)
    }

    private func ratio(_ fg: Color, _ bg: Color, over ground: Color = MB.ground) -> Double {
        let base: RGBA = composite(components(ground), RGBA(r: 0, g: 0, b: 0, a: 1))
        let back: RGBA = composite(components(bg), base)
        let front: RGBA = composite(components(fg), back)
        let l1: Double = luminance(front)
        let l2: Double = luminance(back)
        return (max(l1, l2) + 0.05) / (min(l1, l2) + 0.05)
    }

    private func expect(_ fg: Color, _ bg: Color, over ground: Color = MB.ground, _ name: String) {
        let value: Double = ratio(fg, bg, over: ground)
        XCTAssertGreaterThanOrEqual(value, 4.5, "\(name) \(value)")
    }

    func testInksOnCards() {
        let inks: [(String, Color)] = [("ink", MB.ink), ("inkSoft", MB.inkSoft), ("inkFaint", MB.inkFaint), ("brass", MB.brass), ("brassHi", MB.brassHi), ("gain", MB.gain), ("loss", MB.loss), ("caution", MB.caution), ("info", MB.info)]
        for (name, ink) in inks {
            expect(ink, MB.cardTop, name + " on cardTop")
        }
    }

    func testInksOnPaper() {
        style = .light
        defer { style = .dark }
        let inks: [(String, Color)] = [("ink", MB.ink), ("inkBright", MB.inkBright), ("inkSoft", MB.inkSoft), ("inkFaint", MB.inkFaint), ("brass", MB.brass), ("brassHi", MB.brassHi), ("gain", MB.gain), ("loss", MB.loss), ("caution", MB.caution), ("info", MB.info)]
        for (name, ink) in inks {
            expect(ink, MB.paper, over: MB.paper, name + " on paper")
            expect(ink, MB.glassFillStrong, over: MB.paper, name + " on paper glass")
            expect(ink, MB.well, over: MB.paper, name + " on paper well")
        }
        for area in MBArea.allCases {
            expect(MB.paperOnButton, area.paperButton, over: MB.paper, "\(area) paper button")
            expect(area.paperButton, MB.paper, over: MB.paper, "\(area) paper button edge")
        }
    }

    func testInksOnCardGlass() {
        let gray = CardGlassBackdrop.worstGray
        let backdrop = CardGlassBackdrop.color(gray)
        let inks: [(String, Color)] = [("ink", MB.ink), ("inkBright", MB.inkBright), ("inkSoft", MB.inkSoft), ("brassHi", MB.brassHi)]
        for (name, ink) in inks {
            expect(ink, backdrop, over: backdrop, name + " on worst glass backdrop")
        }
    }

    func testInkOnLitBrass() {
        expect(MB.brassInk, MB.litBrass, "brassInk on litBrass")
    }

    func testInkOnFeatureTint() {
        expect(MB.ink, MB.featureGold, over: MB.ground, "ink on featureGold")
        expect(MB.brassHi, MB.featureGold, over: MB.ground, "brassHi on featureGold")
    }

    func testAccents() {
        let world: [(String, MBAccent)] = [("civic", .civic), ("pledge", .pledge), ("ballot", .ballot), ("oval", .oval), ("shadow", .shadow), ("docket", .docket), ("passport", .passport), ("store", .store), ("news", .news)]
        let apps: [(String, MBAccent)] = PhoneApp.allCases.map { ($0.rawValue, $0.mbAccent) }
        for (name, accent) in apps + world {
            expect(accent.ink, accent.color, name + " ink on color")
            expect(accent.color, MB.cardTop, name + " color on cardTop")
        }
    }

    func testRarity() {
        for rarity in MBRarity.allCases {
            expect(rarity.ink, rarity.color, "\(rarity) ink on color")
            expect(rarity.ink, rarity.vivid, "\(rarity) ink on vivid")
        }
    }

    func testInkOnPicturePlate() {
        expect(MB.ink, MB.picturePlate, over: Color.white, "ink on picturePlate over white")
    }

    func testTextOnAnyPictureBehindTheSharedScrim() {
        let inks: [(String, Color)] = [("ink", MB.ink), ("inkBright", MB.inkBright), ("inkSoft", MB.inkSoft), ("inkFaint", MB.inkFaint), ("brass", MB.brass), ("gain", MB.gain), ("loss", MB.loss)]
        for (name, ink) in inks {
            expect(ink, MB.ground.opacity(MBTextScrim.strong), over: Color.white, name + " on scrim over white")
        }
    }

    func testMeaningInks() {
        expect(MB.gainInk, MB.gain, "gainInk on gain")
        expect(MB.lossInk, MB.loss, "lossInk on loss")
    }

    func testAlarmSeal() {
        expect(MB.alarmInk, MB.alarmLo, "alarmInk on alarmLo")
    }

    private var textInks: [(String, Color)] {
        [("ink", MB.ink), ("inkBright", MB.inkBright), ("inkSoft", MB.inkSoft), ("inkFaint", MB.inkFaint), ("brass", MB.brass), ("brassHi", MB.brassHi), ("brassPale", MB.brassPale), ("gain", MB.gain), ("loss", MB.loss), ("caution", MB.caution), ("info", MB.info)]
    }

    private var surfaces: [(String, Color)] {
        [("ground", MB.ground), ("cardFill", MB.cardFill), ("well", MB.well), ("glassFill", MB.glassFill), ("glassFillStrong", MB.glassFillStrong), ("chromeTop", MB.chromeTop), ("pillTop", MB.pillTop)]
    }

    func testEveryTextTokenOnEverySurfaceInDark() {
        for (inkName, ink) in textInks {
            for (surfaceName, surface) in surfaces {
                expect(ink, surface, over: surface, "\(inkName) on \(surfaceName) dark")
            }
        }
    }

    func testEveryTextTokenOnEverySurfaceInLight() {
        style = .light
        defer { style = .dark }
        for (inkName, ink) in textInks {
            for (surfaceName, surface) in surfaces where surfaceName != "chromeTop" && surfaceName != "pillTop" && surfaceName != "ground" {
                expect(ink, surface, over: MB.paper, "\(inkName) on \(surfaceName) light")
            }
        }
    }

    func testBadgeNumberOnBadge() {
        expect(MB.badgeInk, MB.badge, "badgeInk on badge")
    }

    func testAlarmInkOnAlarmSeal() {
        expect(MB.alarmInk, MB.alarm, "alarmInk on alarm")
    }

    func testBankCardTextOnGoldUnderSheen() {
        for (name, gold) in [("bankGold1", MB.bankGold1), ("bankGold2", MB.bankGold2), ("bankGold3", MB.bankGold3)] {
            expect(MB.inkBright, MB.bankSpecular, over: gold, "inkBright on \(name) with sheen")
        }
    }

    func testPhoneInksOnPhoneSurfaces() {
        let inks: [(String, Color)] = [("phoneInk", MB.phoneInk), ("phoneInkSoft", MB.phoneInkSoft), ("gain", MB.gain), ("loss", MB.loss), ("caution", MB.caution), ("info", MB.info)]
        let card: Color = MBPalette.phone.surface
        for (name, ink) in inks {
            expect(ink, MB.phoneGround, over: MB.phoneGround, name + " on phone ground")
            expect(ink, MB.phoneGroundSecond, over: MB.phoneGroundSecond, name + " on phone second ground")
            expect(ink, MB.phoneSurface, over: MB.phoneGround, name + " on phone surface")
            expect(ink, card, over: MB.phoneGround, name + " on phone card")
        }
    }

    func testPhoneAccentsOnPhoneSurfaces() {
        for app in PhoneApp.allCases where app != .goals {
            let accent: MBAccent = app.mbAccent
            expect(accent.ink, accent.color, app.rawValue + " ink on accent fill")
            expect(accent.color, MB.phoneSurface, over: MB.phoneGround, app.rawValue + " accent on phone surface")
            expect(MB.phoneInk, accent.color.opacity(MBPhoneGlass.selected), over: MB.phoneSurface, app.rawValue + " ink on selected segment")
            for (name, ink) in [("phoneInk", MB.phoneInk), ("phoneInkSoft", MB.phoneInkSoft)] {
                expect(ink, accent.color.opacity(MBPhoneGlass.topGlow), over: MB.phoneGround, app.rawValue + " " + name + " on the top glow")
            }
            expect(MB.phoneInk, accent.color.opacity(MBPhoneGlass.tileGlow), over: MB.phoneSurface, app.rawValue + " ink at the heart of the tile glow")
        }
    }
}
