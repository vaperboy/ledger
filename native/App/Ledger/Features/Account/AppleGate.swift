import SwiftUI

struct AppleGateCard: View {
    var feature: String

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            Text("Sign in with Apple to use \(feature)").mbText(.cardTitle)
            Text("One Apple ID is one online account. Your own game works without it.").mbText(.caption, color: MB.inkSoft)
            SignInButtons(appleOnly: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("apple-gate")
    }
}

struct AppleGate<Content: View>: View {
    @Environment(OnlineSession.self) private var online
    var feature: String
    var openToGuests = false
    @ViewBuilder var content: () -> Content

    var body: some View {
        if online.needsApple || (online.isGuest && !openToGuests) {
            MBScroll { AppleGateCard(feature: feature) }
        } else {
            content()
        }
    }
}
