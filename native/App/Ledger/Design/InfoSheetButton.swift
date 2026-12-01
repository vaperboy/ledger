import SwiftUI

struct InfoSheetButton: View {
    @Environment(\.outsidePalette) private var P
    var title: String
    var text: String
    var label: String = ""
    var identifier: String = ""
    @State private var open = false

    var body: some View {
        Button { MBHaptics.play(.tick); open = true } label: {
            LedgerGlyph(glyph: Glyph.info, size: Theme.Icon.small, tint: P.inkFaint)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel(label.isEmpty ? "About " + title : label)
        .accessibilityIdentifier(identifier)
        .centerSheet(isPresented: $open, title: title, size: .fit) {
            Text(text).popupText(.subtitle)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

/// A one-line note with an (i) beside it: the line says the point, the (i) opens the full explanation.
struct InfoLine: View {
    var short: String
    var title: String
    var full: String
    var tint: Color? = Theme.inkFaint

    init(_ short: String, title: String, full: String, tint: Color? = Theme.inkFaint) {
        self.short = short; self.title = title; self.full = full; self.tint = tint
    }

    var body: some View {
        HStack(alignment: .center, spacing: Theme.Space.s) {
            Text(short).textStyle(.caption, tint: tint).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            InfoSheetButton(title: title, text: full)
        }
    }
}
