import SwiftUI

struct MBHScroll<Content: View>: View {
    var spacing: CGFloat = MB.Space.s
    var bleeds = true
    @ViewBuilder var content: () -> Content

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: spacing, content: content)
        }
        .contentMargins(.horizontal, MB.Space.page, for: .scrollContent)
        .scrollIndicators(.hidden)
        .padding(.horizontal, bleeds ? -MB.Space.page : 0)
    }
}
