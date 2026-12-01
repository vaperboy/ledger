import SwiftUI

struct MBObjectCard: View {
    let title: String
    var detail: String? = nil
    var icon: MBIcon? = nil
    var picture: MBArtKey? = nil
    var identifier: String = ""
    let action: () -> Void

    var body: some View {
        Button {
            MBHaptics.play(.tick)
            action()
        } label: {
            VStack(alignment: .leading, spacing: MB.Space.s) {
                if let picture {
                    MBArt(picture)
                        .frame(height: 56)
                        .clipShape(RoundedRectangle(cornerRadius: MB.Radius.well, style: .continuous))
                } else if let icon {
                    MBIconView(icon, size: 24, color: MB.brass)
                }
                Text(title).mbText(.name, color: MB.ink).lineLimit(2)
                if let detail { Text(detail).mbText(.caption, color: MB.inkSoft).lineLimit(2) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .mbCard()
        }
        .buttonStyle(MBRowButtonStyle())
        .accessibilityIdentifier(identifier)
    }
}
