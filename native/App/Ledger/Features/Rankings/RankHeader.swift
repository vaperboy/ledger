import SwiftUI
import GameCore

struct RankHeader: View {
    @Environment(PhoneTabSelection.self) private var selection
    @Environment(\.mbBack) private var back
    @Environment(\.dismiss) private var dismiss

    private var onReviews: Bool { selection.tab == .reviews }

    var body: some View {
        HStack(spacing: MB.Space.xs) {
            MBAppBack()
                .environment(\.mbBack, onReviews ? { selection.openBoard() } : (back ?? { dismiss() }))
            Spacer(minLength: MB.Space.xs)
            MBAppTools(place: "Rankings")
        }
        .overlay {
            Text(onReviews ? "Customer reviews" : "Rankings")
                .mbText(.screenTitle)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .padding(.horizontal, MB.Space.touch * 2)
                .accessibilityAddTraits(.isHeader)
        }
        .mbHeaderRow(inset: MB.Space.s)
        .padding(.bottom, MB.Space.xxs)
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .accessibilityElement(children: .contain)
    }
}
