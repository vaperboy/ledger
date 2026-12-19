import SwiftUI

struct FeedbackSheet: View {
    @Bindable var model: FeedbackModel
    var onSent: () -> Void
    @Environment(\.popupClose) private var popupClose

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            MBSegmented(selection: $model.kind, items: FeedbackKind.allCases, title: { (k: FeedbackKind) -> String in k.title },
                        style: .range, label: "Type",
                        identifier: { (k: FeedbackKind) -> String in "feedback-kind-" + k.rawValue })
            MBField(text: $model.text, placeholder: model.kind.prompt, lines: 4...8, limit: FeedbackDraft.textLimit)
                .accessibilityLabel("Your message")
                .accessibilityIdentifier("feedback-text")
            if !model.place.isEmpty {
                Text("Screen: " + model.place).mbText(.caption, color: MB.inkSoft)
                    .accessibilityIdentifier("feedback-place")
            }
            screenshotRow
            Text("Sent with: " + model.device.device + ", iOS " + model.device.os + ", build " + model.device.build)
                .mbText(.caption, color: MB.inkFaint)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("feedback-device")
            if let failure = model.failure {
                Text(failure).mbText(.caption, color: MB.loss).fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("feedback-failure")
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil) }
        .mbSheetTitle("Send feedback")
        .mbSheetFooter {
            VStack(spacing: MB.Space.s) {
                Button("Send") {
                    Task {
                        if await model.send() {
                            onSent()
                            popupClose?()
                        }
                    }
                }
                .buttonStyle(MBPrimaryButtonStyle(size: .regular))
                .disabled(!model.canSend)
                .accessibilityIdentifier("feedback-send")
                Button("Cancel") { popupClose?() }.buttonStyle(MBQuietButtonStyle(role: .cancel))
            }
            .environment(\.mbButtonLoading, model.sending)
        }
    }

    @ViewBuilder private var screenshotRow: some View {
        if let data = model.screenshot, let image = UIImage(data: data) {
            HStack(spacing: MB.Space.m) {
                Image(uiImage: image)
                    .resizable().scaledToFill()
                    .frame(width: 56, height: 96)
                    .clipShape(RoundedRectangle(cornerRadius: MB.Radius.control, style: .continuous))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text("Screenshot attached").mbText(.body, color: MB.ink)
                    Text("The screen you came from.").mbText(.caption, color: MB.inkSoft)
                }
                Spacer(minLength: MB.Space.s)
                Button("Remove") { MBHaptics.play(.tick); model.removeScreenshot() }
                    .buttonStyle(MBQuietButtonStyle(textOnly: true))
                    .accessibilityIdentifier("feedback-remove-shot")
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("feedback-shot")
        } else {
            Text("No screenshot attached.").mbText(.caption, color: MB.inkSoft)
                .accessibilityIdentifier("feedback-no-shot")
        }
    }
}
