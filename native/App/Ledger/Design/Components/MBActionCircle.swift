import SwiftUI

struct MBActionCircle: View {
    let icon: MBIcon
    let title: String
    var badge: Int = 0
    var locked: Bool = false
    let action: () -> Void

    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        Button {
            MBHaptics.play(.tick)
            action()
        } label: {
            VStack(spacing: 8) {
                MBIconView(icon, size: 22, color: locked ? MB.inkFaint : MB.brassHi)
                    .frame(width: 58, height: 58)
                    .mbLiquidGlass(Circle(), interactive: true, fallback: MB.glassButtonFill)
                .overlay(alignment: .topTrailing) {
                    if !locked && badge > 0 { MBBadge(count: badge).offset(x: 6, y: -4) }
                }
                .overlay(alignment: .bottomTrailing) {
                    if locked { MBIconView(.lock, size: MB.Icon.s, color: MB.inkFaint).offset(x: 2, y: 2) }
                }
                if !type.isAccessibilitySize {
                    Text(title)
                        .mbText(.caption, color: locked ? MB.inkFaint : MB.ink)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
            }
            .frame(maxWidth: .infinity, minHeight: MB.Space.touch)
            .contentShape(Rectangle())
        }
        .buttonStyle(MBScalePressStyle(scale: 0.94))
        .accessibilityLabel(title)
        .accessibilityValue(locked ? "Locked" : (badge > 0 ? "\(badge) ready" : ""))
        .accessibilityShowsLargeContentViewer {
            MBIconView(icon, size: 22, color: MB.brassHi)
            Text(title)
        }
    }
}
