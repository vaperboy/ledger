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

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            HStack(spacing: MB.Space.m) {
                MBIconView(.licence, size: MB.Icon.l, color: MB.brass)
                    .frame(width: 44, height: 44)
                    .mbWell(radius: 22)
                Text("To: \(to)").mbText(.caption)
            }
            if !note.isEmpty { Text(note).mbText(.body, color: MB.inkSoft) }
            VStack(spacing: 0) {
                MBRow(title: "Fee") { Text(fee).mbText(.bodyStrong) }
                MBRow(title: "Answer expected") { Text(wait).mbText(.bodyStrong) }
            }
            if !caption.isEmpty { Text(caption).mbText(.caption) }
            MBHoldButton(title: button.hasPrefix("Hold") ? button : "Hold to " + button.prefix(1).lowercased() + String(button.dropFirst()),
                         doneTitle: "Sent", tone: .gold, duration: 0.8, identifier: "licence-sign") { send() }
        }
        .centerSheetTitle(title)
        .centerSheetLocked()
        .mbSheetLocked()
    }

    private func send() {
        if closesFirst { onClose(); onSend() } else { onSend() }
    }
}
