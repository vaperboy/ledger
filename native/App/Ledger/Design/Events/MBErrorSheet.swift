import SwiftUI

struct MBErrorSheet: View {
    let title: String
    let text: String
    let canRetry: Bool
    let onRetry: () -> Void
    let onClose: () -> Void

    var body: some View {
        VStack(spacing: MB.Space.l) {
            MBIconView(.warning, size: 28, color: MB.caution)
                .frame(width: 64, height: 64)
                .mbFixedWell(radius: 32)
            Text(title).mbText(.cardTitle, color: MB.ink)
            Text(text).mbText(.body, color: MB.inkSoft).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            VStack(spacing: MB.Space.m) {
                if canRetry {
                    Button("Try again", action: onRetry)
                        .buttonStyle(MBPrimaryButtonStyle(size: .regular))
                        .accessibilityIdentifier("error-retry")
                }
                Button("Close", action: onClose)
                    .buttonStyle(MBQuietButtonStyle())
                    .accessibilityIdentifier("error-ok")
            }
        }
        .padding(MB.Space.page)
        .frame(maxWidth: .infinity)
        .onAppear {
            MBHaptics.play(.refuse)
            MBSound.play(.refuse)
        }
    }
}
