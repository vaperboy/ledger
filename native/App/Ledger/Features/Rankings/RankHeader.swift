import SwiftUI
import GameCore

struct RankHeader: View {
    var body: some View {
        HStack(spacing: MB.Space.xs) {
            MBAppBack()
            Spacer(minLength: MB.Space.xs)
            MBAppTools(place: "Rankings")
        }
        .overlay {
            Text("Rankings")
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
