import SwiftUI

struct MBFloorShadow: View {
    let corners: [CGPoint]
    let softness: CGFloat

    var body: some View {
        Path { (path: inout Path) in
            path.addLines(corners)
            path.closeSubpath()
        }
        .fill(MB.shadowInk.opacity(0.47))
        .blur(radius: softness)
        .accessibilityHidden(true)
    }
}
