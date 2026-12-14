import SwiftUI

struct MBDockBackdrop: View {
    let height: CGFloat
    static let fade: CGFloat = 28

    private var shape: UnevenRoundedRectangle {
        UnevenRoundedRectangle(topLeadingRadius: MB.Radius.stage, topTrailingRadius: MB.Radius.stage, style: .continuous)
    }

    var body: some View {
        ZStack {
            glass
            MBFrost(shape: shape)
        }
        .overlay(alignment: .top) { shape.strokeBorder(MBCardGlass.rim, lineWidth: MB.Stroke.hair) }
        .frame(height: height)
        .frame(maxWidth: .infinity)
        .allowsHitTesting(false)
    }

    @ViewBuilder private var glass: some View {
        if #available(iOS 26.0, *) {
            Color.clear.glassEffect(.regular, in: shape)
        }
    }
}
