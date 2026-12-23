import SwiftUI

struct MBAppBack: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.mbBack) private var back
    @Environment(\.mbHidesBack) private var hidden
    private let color: Color

    init(color: Color = MB.ink) { self.color = color }

    var body: some View {
        if !hidden {
            Button {
                if let back { back() } else { dismiss() }
            } label: {
                MBIconView(.back, size: MB.Icon.l, color: color)
                    .frame(width: MB.Space.touch, height: MB.Space.touch)
                    .contentShape(Rectangle())
            }
            .buttonStyle(MBTouchPressStyle(scale: 0.94))
            .accessibilityLabel("Back")
            .accessibilityIdentifier("back-button")
            .coachAnchor(.back)
        }
    }
}

struct MBAppTools: View {
    @Environment(\.mbHeaderHelp) private var help
    @Environment(\.mbPhoneHome) private var phoneHome
    @Environment(\.mbHidesBack) private var hidesBack
    @Environment(\.mbPalette) private var palette
    @State private var feedback: FeedbackModel?
    private let place: String

    init(place: String) { self.place = place }

    private var plain: MBPalette {
        var look: MBAppLook = palette.look
        look.surface = Color.clear
        look.edge = Color.clear
        return MBPalette.inside(look)
    }

    var body: some View {
        HStack(spacing: 0) {
            if let help { MBHeaderHelpButton(help: help) }
            FeedbackHeaderButton(place: place, model: $feedback)
            if let phoneHome, !hidesBack {
                MBRoundButton(icon: .home, label: "Phone home screen", size: 32) { phoneHome() }
                    .accessibilityIdentifier("phone-home-button")
            }
        }
        .environment(\.mbPalette, plain)
        .mbFeedbackHost($feedback)
    }
}

extension View {
    func mbAppPage() -> some View {
        mbClearsTabBar()
            .background { MBGround() }
            .toolbar(.hidden, for: .navigationBar)
            .navigationBarBackButtonHidden(true)
            .swipeBackEnabled()
    }
}
