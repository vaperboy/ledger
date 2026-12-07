import SwiftUI

struct MBActionCircle: View {
    let icon: MBIcon
    let title: String
    var badge: Int = 0
    let action: () -> Void

    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        Button {
            MBHaptics.play(.tick)
            action()
        } label: {
            VStack(spacing: 8) {
                ZStack {
                    Circle().fill(MB.glassButtonFill)
                    Circle().fill(MB.glassPanelSheen)
                    Circle().strokeBorder(MB.glassButtonRim, lineWidth: MB.Stroke.hair)
                    MBIconView(icon, size: 22, color: MB.brassHi)
                }
                .frame(width: 58, height: 58)
                .mbLift(.chrome)
                .overlay(alignment: .topTrailing) {
                    if badge > 0 { MBBadge(count: badge).offset(x: 6, y: -4) }
                }
                if !type.isAccessibilitySize {
                    Text(title)
                        .mbText(.caption, color: MB.ink)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
            }
            .frame(maxWidth: .infinity, minHeight: MB.Space.touch)
            .contentShape(Rectangle())
        }
        .buttonStyle(MBScalePressStyle(scale: 0.94))
        .accessibilityLabel(title)
        .accessibilityValue(badge > 0 ? "\(badge) ready" : "")
        .accessibilityShowsLargeContentViewer {
            MBIconView(icon, size: 22, color: MB.brassHi)
            Text(title)
        }
    }
}
