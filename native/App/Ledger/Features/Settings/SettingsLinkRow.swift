import SwiftUI

struct SettingsLinkRow: View {
    let icon: MBIcon
    let title: String
    let detail: String
    let identifier: String
    let action: () -> Void

    var body: some View {
        Button {
            MBHaptics.play(.tick)
            action()
        } label: {
            MBRow(title: title, subtitle: detail, chevron: true, leading: { MBIconWell(icon: icon) })
        }
        .buttonStyle(MBRowButtonStyle())
        .accessibilityIdentifier(identifier)
    }
}
