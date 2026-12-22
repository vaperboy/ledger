import SwiftUI

enum MBBackgroundDim {
    static let strengths: [String: Double] = [
        "screen.default": 0.58,
        "screen.fog": 0.75,
        "screen.brickloft": 0.80,
        "screen.citynight": 0.59,
        "screen.library": 0.72,
        "screen.tradingfloor": 0.65,
        "screen.dawn": 0.74,
        "screen.sand": 0.77,
        "screen.harbour": 0.51,
        "screen.yachtsunset": 0.75,
        "screen.velvetvault": 0.67,
        "screen.aurorapeaks": 0.77,
    ]

    static let unmeasured: Double = 0.85

    static func strength(for id: String) -> Double { strengths[id] ?? unmeasured }

}

struct MBCardFill<S: Shape>: View {
    var shape: S
    @Environment(\.mbPaper) private var paper
    @Environment(\.mbPalette) private var palette

    var body: some View {
        if palette.isPhone {
            shape.fill(palette.surface)
        } else if paper {
            shape.fill(MB.cardBottom)
        } else {
            MBFrost(shape: shape)
        }
    }
}
