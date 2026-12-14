import SwiftUI

enum MBGlassTint {
    static let underlayStrength = 0.26
    static let tintStrength = 0.28
    static let accentStrength = 0.10
    static let pressedAccentStrength = 0.16
    static let sheenStrength = 0.06
    static let fallbackId = "screen.default"

    static func color(for id: String?) -> Color {
        let hex = MBGlassTintTable.hex[id ?? fallbackId] ?? MBGlassTintTable.hex[fallbackId] ?? 0x3F69A8
        return Color(hex: hex)
    }
}

struct MBButtonGlassSurface<S: InsettableShape>: View {
    let shape: S
    let tint: Color
    var accent: Color = .clear
    var pressed = false

    private var rim: LinearGradient {
        LinearGradient(colors: [Color.white.opacity(0.55), Color.white.opacity(0.10), tint.opacity(0.45)], startPoint: .top, endPoint: .bottom)
    }

    var body: some View {
        ZStack {
            shape.fill(MB.ground.opacity(MBGlassTint.underlayStrength))
            glass
            shape.fill(LinearGradient(colors: [Color.white.opacity(MBGlassTint.sheenStrength), Color.white.opacity(0)], startPoint: .top, endPoint: .center))
            shape.fill(accent.opacity(pressed ? MBGlassTint.pressedAccentStrength : MBGlassTint.accentStrength))
        }
        .overlay { shape.strokeBorder(rim, lineWidth: 1).allowsHitTesting(false) }
    }

    @ViewBuilder private var glass: some View {
        if #available(iOS 26.0, *) {
            Color.clear.glassEffect(.regular.tint(tint.opacity(MBGlassTint.tintStrength)), in: shape)
        } else {
            ZStack {
                shape.fill(.ultraThinMaterial)
                shape.fill(tint.opacity(MBGlassTint.tintStrength))
            }
        }
    }
}

struct MBPaperButtonGlassSurface<S: InsettableShape>: View {
    let shape: S
    let color: Color
    var pressed = false

    var body: some View {
        ZStack {
            shape.fill(color.opacity(pressed ? 0.80 : 0.92))
            shape.fill(LinearGradient(colors: [Color.white.opacity(0.18), Color.white.opacity(0)], startPoint: .top, endPoint: .center))
        }
        .overlay { shape.strokeBorder(LinearGradient(colors: [Color.white.opacity(0.55), Color.white.opacity(0.08)], startPoint: .top, endPoint: .bottom), lineWidth: 1).allowsHitTesting(false) }
    }
}
