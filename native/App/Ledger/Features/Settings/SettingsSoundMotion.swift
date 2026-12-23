import SwiftUI

struct SettingsSoundMotion: View {
    @Environment(\.ledgerReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: MB.Space.gutter) {
            WardrobeSettingsPart()
            MBCardSection("Motion") {
                MBRow(title: "Reduce Motion", subtitle: "Follows iOS Settings, Accessibility.",
                      trailing: { Text(reduceMotion ? "On" : "Off").mbText(.rowFigure, color: MB.ink) })
                    .accessibilityIdentifier("settings-motion")
            }
        }
    }
}
