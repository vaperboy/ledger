import SwiftUI

struct LaunchHold: View {
    @State private var slow = false

    var body: some View {
        ZStack {
            Theme.page.ignoresSafeArea()
            if slow { ProgressView().tint(Theme.gold).transition(.opacity) }
        }
        .task {
            try? await Task.sleep(for: .milliseconds(800))
            withAnimation(.easeOut(duration: 0.2)) { slow = true }
        }
        .accessibilityElement()
        .accessibilityLabel("Loading your game")
    }
}
