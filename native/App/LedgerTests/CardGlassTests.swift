import SwiftUI
import UIKit
import XCTest
@testable import Ledger

enum CardGlassBackdrop {
    static let faintNeeded = 4.5

    static func linear(_ c: Double) -> Double {
        c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
    }

    static func encoded(_ l: Double) -> Double {
        l <= 0.0031308 ? l * 12.92 : 1.055 * pow(l, 1 / 2.4) - 0.055
    }

    static func luminance(_ color: Color) -> Double {
        var r: CGFloat = 0
        var g: CGFloat = 0
        var b: CGFloat = 0
        var a: CGFloat = 0
        UIColor(color).resolvedColor(with: UITraitCollection(userInterfaceStyle: .dark)).getRed(&r, green: &g, blue: &b, alpha: &a)
        return 0.2126 * linear(Double(r)) + 0.7152 * linear(Double(g)) + 0.0722 * linear(Double(b))
    }

    static var dimmedWallpaperGray: Double {
        let faint = luminance(MB.inkFaint)
        return encoded((faint + 0.05) / faintNeeded - 0.05)
    }

    static var worstGray: Double {
        let filled = dimmedWallpaperGray * (1 - MBCardGlass.fill) + MBCardGlass.fill
        return filled * (1 - MBCardGlass.sheen) + MBCardGlass.sheen
    }

    static func color(_ gray: Double) -> Color {
        Color(red: gray, green: gray, blue: gray)
    }
}

@MainActor
final class CardGlassTests: XCTestCase {
    private func ratio(_ ink: Color, over backdrop: Color) -> Double {
        let l1 = CardGlassBackdrop.luminance(ink)
        let l2 = CardGlassBackdrop.luminance(backdrop)
        return (max(l1, l2) + 0.05) / (min(l1, l2) + 0.05)
    }

    func testBodyTextOnWorstGlass() {
        let value = ratio(MB.ink, over: CardGlassBackdrop.color(CardGlassBackdrop.worstGray))
        XCTAssertGreaterThanOrEqual(value, 4.5, "ink \(value)")
    }

    func testSecondaryTextOnWorstGlass() {
        let value = ratio(MB.inkSoft, over: CardGlassBackdrop.color(CardGlassBackdrop.worstGray))
        XCTAssertGreaterThanOrEqual(value, 4.5, "inkSoft \(value)")
    }

    func testPhoneInksOnWorstPhoneCard() {
        for app in PhoneApp.allCases where app != .goals {
            for (name, ink) in [("ink", MBAppLook.phoneHome.ink), ("inkSoft", MBAppLook.phoneHome.inkSoft)] {
                XCTAssertGreaterThanOrEqual(ratio(ink, over: phoneCard(app.look.accent)), 4.5, "\(app.rawValue) \(name)")
            }
        }
    }

    private func phoneCard(_ accent: Color) -> Color {
        let glowed: [Double] = mix(rgb(MBAppLook.phoneHome.ground), rgb(accent), MBPhoneGlass.topGlow)
        let card: [Double] = mix(glowed, rgb(MBAppLook.phoneHome.surface), alpha(MBAppLook.phoneHome.surface))
        return Color(red: card[0], green: card[1], blue: card[2])
    }

    private func alpha(_ color: Color) -> Double {
        var a: CGFloat = 0
        UIColor(color).resolvedColor(with: UITraitCollection(userInterfaceStyle: .dark)).getRed(nil, green: nil, blue: nil, alpha: &a)
        return Double(a)
    }

    private func rgb(_ color: Color) -> [Double] {
        var r: CGFloat = 0
        var g: CGFloat = 0
        var b: CGFloat = 0
        var a: CGFloat = 0
        UIColor(color).resolvedColor(with: UITraitCollection(userInterfaceStyle: .dark)).getRed(&r, green: &g, blue: &b, alpha: &a)
        return [Double(r), Double(g), Double(b)]
    }

    private func mix(_ base: [Double], _ over: [Double], _ amount: Double) -> [Double] {
        zip(base, over).map { (p: (Double, Double)) -> Double in p.0 * (1 - amount) + p.1 * amount }
    }

    func testStrengthsStayInRange() {
        let strengths = [MBCardGlass.fill, MBCardGlass.shade, MBGlassTint.frostStrength, MBCardGlass.sheen, MBCardGlass.tint, MBCardGlass.rimTop, MBCardGlass.rimBottom, MBCardGlass.insetWellFill, MBCardGlass.insetGlassFill, MBCardGlass.insetStrongShade]
        for value in strengths {
            XCTAssertGreaterThan(value, 0)
            XCTAssertLessThan(value, 1)
        }
        XCTAssertGreaterThan(MBCardGlass.rimTop, MBCardGlass.rimBottom)
    }
}
