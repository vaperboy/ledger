import SwiftUI

struct SignPopup: View {
    var title: String
    var to: String
    var note: String
    var fee: String
    var wait: String
    var button: String
    var caption: String = ""
    var closesFirst: Bool = true
    var onSend: () -> Void
    var onClose: () -> Void
    @Environment(\.mbPalette) private var palette

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            HStack(spacing: MB.Space.m) {
                MBIconView(.licence, size: MB.Icon.l, color: MB.brass)
                    .frame(width: 44, height: 44)
                    .background(Circle().fill(palette.well))
                Text("To: \(to)").mbText(.caption)
            }
            if !note.isEmpty { Text(note).mbText(.body, color: MB.inkSoft) }
            MBRowStack(inset: 0) {
                MBRow(title: "Fee") { Text(fee).mbText(.bodyStrong) }
                MBRow(title: "Answer expected") { Text(wait).mbText(.bodyStrong) }
            }
            if !caption.isEmpty { Text(caption).mbText(.caption) }
            MBConfirmButton(title: button,
                         doneTitle: "Sent", tone: .gold, identifier: "licence-sign") { send() }.direct()
        }
        .mbSheetTitle(title)
        .mbSheetLocked()
        .mbSheetLocked()
    }

    private func send() {
        if closesFirst { onClose(); onSend() } else { onSend() }
    }
}
