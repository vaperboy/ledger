import SwiftUI

struct MBDockBackdrop: View {
    let height: CGFloat
    @Environment(\.mbTheme) private var theme
    static let fade: CGFloat = 28

    var body: some View {
        theme.ground
            .frame(height: height)
            .frame(maxWidth: .infinity)
            .allowsHitTesting(false)
    }
}
