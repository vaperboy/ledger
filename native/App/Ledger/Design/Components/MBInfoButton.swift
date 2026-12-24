import SwiftUI

struct MBInfoButton: View {
    var title: String
    var text: String
    var label: String = ""
    var identifier: String = ""
    @State private var open = false

    var body: some View {
        Button { MBHaptics.play(.tick); open = true } label: {
            MBIconView(.info, size: MB.Icon.s, color: MB.inkFaint)
                .frame(width: MB.Space.touch, height: MB.Space.touch)
                .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
        .accessibilityLabel(label.isEmpty ? "About " + title : label)
        .accessibilityIdentifier(identifier)
        .mbSheet(isPresented: $open, title: title, detent: .card) {
            Text(text).mbText(.body, color: MB.inkSoft)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

struct MBInfoLine: View {
    var short: String
    var title: String
    var full: String
    var tint: Color = MB.inkFaint

    init(_ short: String, title: String, full: String, tint: Color = MB.inkFaint) {
        self.short = short
        self.title = title
        self.full = full
        self.tint = tint
    }

    var body: some View {
        HStack(alignment: .center, spacing: MB.Space.s) {
            Text(short).mbText(.caption, color: tint).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            MBInfoButton(title: title, text: full)
        }
    }
}
