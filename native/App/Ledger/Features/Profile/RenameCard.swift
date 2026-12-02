import SwiftUI

struct RenameCard<Status: View>: View {
    var placeholder: String
    @Binding var text: String
    var note: String
    var buttonTitle: String
    var enabled: Bool
    var capitalization: TextInputAutocapitalization = .never
    var identifier: String
    var onSubmit: () -> Void
    @ViewBuilder var status: () -> Status
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            MBField(text: $text)
                .textInputAutocapitalization(capitalization).autocorrectionDisabled()
                .focused($focused)
                .submitLabel(.done)
                .onSubmit { if enabled { onSubmit() } }
                .accessibilityIdentifier(identifier + "-field")
            status()
            if !note.isEmpty { Text(note).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true) }
            Button(buttonTitle) { MBHaptics.play(.tick); onSubmit() }
                .buttonStyle(MBPrimaryButtonStyle(size: .regular))
                .disabled(!enabled)
                .accessibilityIdentifier(identifier + "-save")
        }
        .onAppear { focused = true }
    }
}
