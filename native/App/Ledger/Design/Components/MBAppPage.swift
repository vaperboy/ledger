import SwiftUI

struct MBAppBack: View {
    var color: Color = MB.ink
    @Environment(\.dismiss) private var dismiss
    @Environment(\.mbBack) private var back
    @Environment(\.mbHidesBack) private var hidesBack

    var body: some View {
        if !hidesBack {
            Button {
                MBHaptics.play(.tick)
                if let back { back() } else { dismiss() }
            } label: {
                MBIconView(.back, size: MB.Icon.l, color: color)
                    .frame(width: MB.Space.touch, height: MB.Space.touch)
                    .contentShape(Rectangle())
            }
            .buttonStyle(MBPressStyle())
            .accessibilityLabel("Back")
            .accessibilityIdentifier("back-button")
            .coachAnchor(.back)
        }
    }
}

struct MBAppTools: View {
    let place: String
    @Environment(\.mbHeaderHelp) private var help
    @Environment(\.mbPhoneHome) private var phoneHome
    @Environment(\.mbHidesBack) private var hidesBack
    @State private var feedback: FeedbackModel?

    var body: some View {
        HStack(spacing: MB.Space.s) {
            if let help { MBHeaderHelpButton(help: help) }
            FeedbackHeaderButton(place: place, model: $feedback)
            if let phoneHome, !hidesBack {
                MBRoundButton(icon: .home, label: "Phone home screen", size: 32) { phoneHome() }
                    .accessibilityIdentifier("phone-home-button")
            }
        }
        .mbFeedbackHost($feedback)
    }
}

private struct MBAppPageModifier<Header: View, Ground: View>: ViewModifier {
    let title: String
    let header: Header
    let ground: Ground
    @Environment(\.mbTrail) private var parentTrail

    func body(content: Content) -> some View {
        VStack(spacing: 0) {
            header.zIndex(1)
            content
                .environment(\.mbBack, nil)
                .contentMargins(.bottom, MB.Space.l, for: .scrollContent)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .mbClearsTabBar()
        .background { ground }
        .toolbar(.hidden, for: .navigationBar)
        .navigationBarBackButtonHidden(true)
        .swipeBackEnabled()
        .environment(\.mbTrail, parentTrail + [title])
    }
}

extension View {
    func mbAppPage<Header: View>(title: String, @ViewBuilder header: () -> Header) -> some View {
        modifier(MBAppPageModifier(title: title, header: header(), ground: MBGround()))
    }

    func mbAppPage<Header: View, Ground: View>(title: String, @ViewBuilder header: () -> Header, @ViewBuilder ground: () -> Ground) -> some View {
        modifier(MBAppPageModifier(title: title, header: header(), ground: ground()))
    }
}
