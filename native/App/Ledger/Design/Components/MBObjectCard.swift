import SwiftUI

struct MBObjectCard: View {
    let icon: MBIcon
    let name: String
    let detail: String

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            MBIconView(icon, size: 22, color: MB.brass)
            Text(name).mbText(.name, color: MB.ink)
            Text(detail).mbText(.caption, color: MB.inkFaint).lineLimit(2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
        .accessibilityElement(children: .combine)
    }
}
