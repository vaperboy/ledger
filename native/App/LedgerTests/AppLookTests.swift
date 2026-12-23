import SwiftUI
import UIKit
import XCTest
@testable import Ledger

@MainActor
final class AppLookTests: XCTestCase {
    private struct RGBA {
        var r: Double
        var g: Double
        var b: Double
        var a: Double
    }

    private func components(_ color: Color, light: Bool) -> RGBA {
        var r: CGFloat = 0
        var g: CGFloat = 0
        var b: CGFloat = 0
        var a: CGFloat = 0
        let traits = UITraitCollection(userInterfaceStyle: light ? .light : .dark)
        UIColor(color).resolvedColor(with: traits).getRed(&r, green: &g, blue: &b, alpha: &a)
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

    private func expect(_ fg: Color, _ bg: Color, _ look: MBAppLook, _ name: String) {
        let ground: RGBA = components(look.ground, light: look.isLight)
        let back: RGBA = composite(components(bg, light: look.isLight), ground)
        let front: RGBA = composite(components(fg, light: look.isLight), back)
        let l1: Double = luminance(front)
        let l2: Double = luminance(back)
        let ratio: Double = (max(l1, l2) + 0.05) / (min(l1, l2) + 0.05)
        XCTAssertGreaterThanOrEqual(ratio, 4.5, "\(look.id) \(name) \(ratio)")
    }

    func testEveryAppHasALook() {
        for app in PhoneApp.allCases {
            XCTAssertTrue(MBAppLook.all.contains(app.look), app.rawValue)
        }
        XCTAssertEqual(Set(MBAppLook.all.map { (l: MBAppLook) -> String in l.id }).count, MBAppLook.all.count)
    }

    func testEveryLookReadsOnItsSurfaces() {
        for look in MBAppLook.all {
            let inks: [(String, Color)] = [("ink", look.ink), ("inkSoft", look.inkSoft), ("accent", look.accent), ("gain", look.gain), ("loss", look.loss), ("warn", look.warn)]
            let backs: [(String, Color)] = [("ground", look.ground), ("surface", look.surface), ("raised", look.raised), ("well", look.well)]
            for (inkName, ink) in inks {
                for (backName, back) in backs {
                    expect(ink, back, look, inkName + " on " + backName)
                }
            }
            expect(look.onAccent, look.accent, look, "onAccent on accent")
            expect(look.ink, look.selected, look, "ink on selected")
            expect(look.ground, look.gain, look, "ground on gain")
            expect(look.ground, look.loss, look, "ground on loss")
            expect(look.ground, look.warn, look, "ground on warn")
        }
    }

    func testEveryLookFontResolves() {
        for look in MBAppLook.all {
            for family in [look.fonts.title, look.fonts.body, look.fonts.figure] {
                for weight in [600, 800] {
                    guard let name = family.postScriptName(weight: CGFloat(weight)) else {
                        XCTAssertEqual(family, .system, look.id)
                        continue
                    }
                    XCTAssertNotNil(UIFont(name: name, size: 17), "\(look.id) \(name)")
                }
            }
        }
    }

    func testEveryAppRouteWearsItsOwnLook() {
        for app in PhoneApp.allCases {
            XCTAssertEqual(NavRoute.app(app).look, app.look, app.rawValue)
        }
        XCTAssertEqual([NavRoute.app(.inbox), .company(1)].look, .inbox)
        XCTAssertEqual([NavRoute]().look, .phoneHome)
        XCTAssertNil(NavRoute.franchises.look)
    }
}
