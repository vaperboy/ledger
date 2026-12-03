import SwiftUI

struct HomeSkeleton: View {
    private let heights: [CGFloat] = [186, 156, 112, 48]

    var body: some View {
        VStack(spacing: MB.Space.gutter) {
            block(MB.Space.xxl + MB.Space.l)
            ForEach(0..<heights.count, id: \.self) { (i: Int) in block(heights[i]) }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, MB.Space.page)
        .padding(.top, MB.Space.s)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(MBGround(accent: nil))
        .accessibilityHidden(true)
        .accessibilityIdentifier("home-skeleton")
    }

    private func block(_ height: CGFloat) -> some View {
        let shape = RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous)
        return shape.fill(MB.cardFill)
            .overlay(shape.strokeBorder(MB.cardHair, lineWidth: MB.Stroke.hair))
            .frame(height: height)
    }
}
