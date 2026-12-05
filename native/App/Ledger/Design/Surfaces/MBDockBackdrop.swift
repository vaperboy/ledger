import SwiftUI

struct MBDockBackdrop: View {
    let height: CGFloat
    var bleeds = true
    static let fade: CGFloat = 28

    var body: some View {
        MB.ground
            .frame(height: height)
            .frame(maxWidth: .infinity)
            .ignoresSafeArea(edges: bleeds ? .bottom : [])
            .allowsHitTesting(false)
    }
}
