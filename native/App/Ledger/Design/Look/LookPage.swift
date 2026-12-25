import SwiftUI

struct LookPage<Content: View>: View {
    private let title: String
    private let detail: String
    private let sky: CGFloat
    private let add: (() -> Void)?
    private let addIdentifier: String
    private let content: Content
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var type

    init(title: String, detail: String = "", sky: CGFloat = 0, add: (() -> Void)? = nil, addIdentifier: String = "", @ViewBuilder content: () -> Content) {
        self.title = title
        self.detail = detail
        self.sky = sky
        self.add = add
        self.addIdentifier = addIdentifier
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
                    .padding(.top, type.isAccessibilitySize ? 0 : sky)
            }
        }
        .mbClearsTabBar { LookBackdrop(backgroundID: background) }
        .environment(\.mbSheetLook, look)
        .toolbar(.hidden, for: .navigationBar)
        .navigationBarBackButtonHidden(true)
        .swipeBackEnabled()
    }

    private var header: some View {
        ZStack {
            VStack(spacing: 0) {
                if !title.isEmpty {
                    Text(title)
                        .mbText(.screenTitle, color: .white)
                        .lineLimit(2)
                        .minimumScaleFactor(0.8)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader)
                }
                if !detail.isEmpty {
                    Text(detail).mbText(.caption, color: .white).lineLimit(1).minimumScaleFactor(0.8)
                }
            }
            .multilineTextAlignment(.center)
            .mbPictureText()
            .frame(maxWidth: .infinity)
            .padding(.horizontal, MB.Space.touch + MB.Space.s)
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
                Spacer(minLength: MB.Space.s)
                if let add { addButton(add) }
            }
        }
        .mbHeaderRow()
    }

    private func addButton(_ add: @escaping () -> Void) -> some View {
        let look: PlayerLook = PlayerLook.forBackground(id: PlayerLook.equippedBackgroundID())
        return Button {
            MBHaptics.play(.tick)
            add()
        } label: {
            MBIconView(.plus, size: MB.Icon.l, color: look.buttonInk)
                .frame(width: MB.Space.touch, height: MB.Space.touch)
                .background(Circle().fill(look.button))
                .contentShape(Circle())
        }
        .buttonStyle(MBScalePressStyle(scale: 0.94))
        .accessibilityLabel("Add to group")
        .accessibilityIdentifier(addIdentifier)
    }
}
