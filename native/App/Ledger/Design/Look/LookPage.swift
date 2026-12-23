import SwiftUI

struct LookPage<Content: View>: View {
    private let title: String
    private let detail: String
    private let content: Content
    @Environment(\.dismiss) private var dismiss

    init(title: String, detail: String = "", @ViewBuilder content: () -> Content) {
        self.title = title
        self.detail = detail
        self.content = content()
    }

    var body: some View {
        let background: String = PlayerLook.equippedBackgroundID()
        let look: PlayerLook = PlayerLook.forBackground(id: background)
        VStack(spacing: 0) {
            header
            MBScroll(lazy: false) {
                LookPanel(look: look) { content }
                    .padding(.horizontal, -MB.Space.page)
            }
        }
        .mbClearsTabBar()
        .background(LookBackdrop(backgroundID: background))
        .toolbar(.hidden, for: .navigationBar)
        .navigationBarBackButtonHidden(true)
        .swipeBackEnabled()
    }

    private var header: some View {
        HStack(spacing: MB.Space.m) {
            Button {
                MBHaptics.play(.tick)
                dismiss()
            } label: {
                MBIconView(.back, size: MB.Icon.m, color: .white)
                    .frame(width: MB.Space.touch, height: MB.Space.touch)
                    .background(Circle().fill(LookTone.scrimColour.color.opacity(0.55)))
                    .contentShape(Circle())
            }
            .buttonStyle(MBScalePressStyle(scale: 0.94))
            .accessibilityLabel("Back")
            .accessibilityIdentifier("back-button")
            Text(title)
                .mbText(.pageTitle, color: .white)
                .lineLimit(2)
                .minimumScaleFactor(0.6)
                .mbPictureText()
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: MB.Space.s)
            if !detail.isEmpty {
                Text(detail).mbText(.body, color: .white).lineLimit(2).mbPictureText()
            }
        }
        .padding(.horizontal, MB.Space.page)
        .padding(.vertical, MB.Space.s)
    }
}
