import SwiftUI

enum MBCardGlass {
    static let fill = 0.05
    static let shade = 0.14
    static let sheen = 0.05
    static let tint = 0.30
    static let rimTop = 0.38
    static let rimBottom = 0.10
    static let insetWellFill = 0.06
    static let insetGlassFill = 0.08
    static let insetStrongShade = 0.18

    static let rim = LinearGradient(colors: [Color.white.opacity(rimTop), Color.white.opacity(rimBottom)], startPoint: .top, endPoint: .bottom)
}

struct MBFrost<S: Shape>: View {
    let shape: S
    var fillStrength = MBCardGlass.fill
    var sheenStrength = MBCardGlass.sheen
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        ZStack {
            shape.fill(MB.ground.opacity(reduceTransparency ? 1 : MBCardGlass.shade))
            shape.fill(Color.white.opacity(fillStrength))
            shape.fill(LinearGradient(colors: [Color.white.opacity(sheenStrength), Color.white.opacity(0)], startPoint: .top, endPoint: .center))
        }
    }
}
