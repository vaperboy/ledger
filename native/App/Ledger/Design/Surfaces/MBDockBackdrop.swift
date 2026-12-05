import SwiftUI

struct MBDockBackdrop: View {
    let height: CGFloat
    static let fade: CGFloat = 28

    var body: some View {
        MB.ground
            .frame(height: height)
            .frame(maxWidth: .infinity)
            .allowsHitTesting(false)
    }
}
