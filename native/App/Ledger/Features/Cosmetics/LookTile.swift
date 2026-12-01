import SwiftUI

struct LookTile<Art: View>: View {
    var title: String
    var note: String
    var worn: Bool
    var wornText: String = "Equipped"
    var locked: Bool
    var id: String
    var art: Art
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: MB.Space.xs) {
                art
                    .saturation(locked ? 0 : 1)
                    .opacity(locked ? 0.45 : 1)
                    .overlay(alignment: .bottomTrailing) {
                        if locked { MBIconView(.lock, size: 14, color: MB.inkSoft).padding(MB.Space.xs) }
                    }
                Text(title).mbText(.caption, color: locked ? MB.inkFaint : MB.inkSoft).lineLimit(1).minimumScaleFactor(0.8)
                Text(worn ? wornText : note).mbText(.caption, color: worn ? MB.gain : MB.inkFaint).lineLimit(3).multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity, minHeight: 104, alignment: .top)
            .padding(.vertical, MB.Space.xs - MB.Space.l)
            .padding(.horizontal, MB.Space.xs - MB.Space.l)
            .mbCard(radius: MB.Radius.well, lift: .flat)
            .overlay(RoundedRectangle(cornerRadius: MB.Radius.well, style: .continuous).strokeBorder(worn ? MB.brassHi : Color.clear, lineWidth: 1.5))
            .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
        .accessibilityLabel(title + (worn ? ", " + wornText : (locked ? ", locked. " + note : "")))
        .accessibilityAddTraits(worn ? .isSelected : [])
        .accessibilityIdentifier("customise-" + id)
    }
}
