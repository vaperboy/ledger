import SwiftUI

struct AppleGate<Content: View>: View {
    @Environment(OnlineSession.self) private var online
    var openToGuests = false
    @ViewBuilder var content: () -> Content

    var body: some View {
        if online.needsApple || (online.isGuest && !openToGuests) {
            SignInFirst()
        } else {
            content()
        }
    }
}

struct SignInFirst: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        AccountPage(close: { dismiss() })
            .toolbar(.hidden, for: .navigationBar)
    }
}
