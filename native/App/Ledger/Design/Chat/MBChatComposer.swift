import SwiftUI

struct MBChatComposer: View {
    static let limit = 280

    @Binding var text: String
    var placeholder = "Write a message"
    var chips: [String] = []
    var onChip: ((String) -> Void)? = nil
    let onSend: (String) -> Void

    private var clamped: Binding<String> {
        Binding(get: { text }, set: { (v: String) -> Void in text = String(v.prefix(Self.limit)) })
    }

    private var trimmed: String { text.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            if !chips.isEmpty {
                ScrollView(.horizontal) {
                    HStack(spacing: MB.Space.s) {
                        ForEach(chips, id: \.self) { (c: String) in
                            MBChip(title: c) { onChip?(c) }
                        }
                    }
                }
                .scrollIndicators(.hidden)
            }
            HStack(alignment: .bottom, spacing: MB.Space.s) {
                MBField(text: clamped)
                    .frame(minHeight: 44)
                    .overlay(alignment: .leading) {
                        if text.isEmpty {
                            Text(placeholder).mbText(.body, color: MB.inkFaint).padding(.leading, 12).allowsHitTesting(false)
                        }
                    }
                    .accessibilityLabel(placeholder)
                    .accessibilityIdentifier("chat-composer")
                MBRoundButton(icon: .arrowRight, label: "Send", size: 40, lit: true, action: send)
                    .disabled(trimmed.isEmpty)
                    .opacity(trimmed.isEmpty ? 0.4 : 1)
                    .accessibilityIdentifier("chat-send")
            }
        }
        .padding(MB.Space.l)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(MB.well)
        .overlay(alignment: .top) { Rectangle().fill(MB.hair).frame(height: MB.Stroke.hair) }
    }

    private func send() {
        let line: String = trimmed
        guard !line.isEmpty else { return }
        MBHaptics.play(.press)
        MBSound.play(.tap)
        text = ""
        onSend(line)
    }
}
