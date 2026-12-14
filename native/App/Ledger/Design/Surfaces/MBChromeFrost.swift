import SwiftUI

struct MBChromeFrost<S: Shape>: View {
    let shape: S

    var body: some View {
        ZStack {
            shape.fill(.ultraThinMaterial)
            shape.fill(Color.white.opacity(MBCardGlass.fill))
            shape.fill(LinearGradient(colors: [Color.white.opacity(MBCardGlass.sheen), Color.white.opacity(0)], startPoint: .top, endPoint: .center))
        }
    }
}
