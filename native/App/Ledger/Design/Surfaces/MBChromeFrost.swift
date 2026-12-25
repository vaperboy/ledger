import SwiftUI

struct MBChromeFrost<S: Shape>: View {
    let shape: S
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        ZStack {
            if reduceTransparency {
                shape.fill(MB.ground)
            } else {
                shape.fill(.ultraThinMaterial)
            }
            shape.fill(Color.white.opacity(MBCardGlass.fill))
            shape.fill(LinearGradient(colors: [Color.white.opacity(MBCardGlass.sheen), Color.white.opacity(0)], startPoint: .top, endPoint: .center))
        }
    }
}
