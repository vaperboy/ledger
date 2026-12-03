import SwiftUI

struct ReminderPromptSheet: View {
    let close: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.l) {
            Text("Get a reminder when a decision is about to expire or your cash runs low.")
                .mbText(.body, color: MB.ink)
                .fixedSize(horizontal: false, vertical: true)
            VStack(spacing: MB.Space.s) {
                Button("Allow reminders") {
                    Reminders.requestPermission()
                    close()
                }
                .buttonStyle(MBPrimaryButtonStyle(size: .large))
                .accessibilityIdentifier("reminders-allow")
                Button("Not now", action: close)
                    .buttonStyle(MBSecondaryButtonStyle(size: .regular))
                    .accessibilityIdentifier("reminders-later")
            }
        }
    }
}
