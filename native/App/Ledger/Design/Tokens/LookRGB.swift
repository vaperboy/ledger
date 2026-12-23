import SwiftUI

struct LookRGB: Equatable, Sendable {
    var r: Double
    var g: Double
    var b: Double

    init(_ hex: UInt32) {
        r = Double((hex >> 16) & 0xFF) / 255
        g = Double((hex >> 8) & 0xFF) / 255
        b = Double(hex & 0xFF) / 255
    }

    init(r: Double, g: Double, b: Double) {
        self.r = r
        self.g = g
        self.b = b
    }

    var color: Color { Color(.sRGB, red: r, green: g, blue: b, opacity: 1) }

    func over(_ under: LookRGB, alpha: Double) -> LookRGB {
        LookRGB(r: r * alpha + under.r * (1 - alpha), g: g * alpha + under.g * (1 - alpha), b: b * alpha + under.b * (1 - alpha))
    }

    var luminance: Double {
        func linear(_ c: Double) -> Double { c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
        return 0.2126 * linear(r) + 0.7152 * linear(g) + 0.0722 * linear(b)
    }

    func contrast(_ other: LookRGB) -> Double {
        let a: Double = luminance
        let c: Double = other.luminance
        return (max(a, c) + 0.05) / (min(a, c) + 0.05)
    }
}
