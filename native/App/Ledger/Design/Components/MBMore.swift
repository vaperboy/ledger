import SwiftUI

struct MBMoreLine: View {
    var hint: String
    var id: String
    var action: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            MBHairline()
            Button { MBHaptics.play(.select); action() } label: {
                HStack(spacing: MB.Space.s) {
                    Text("More").mbText(.name, color: MB.ink)
                    Spacer(minLength: MB.Space.s)
                    Text(hint).mbText(.caption, color: MB.inkSoft).lineLimit(2).multilineTextAlignment(.trailing)
                    MBIconView(.chevron, size: MB.Icon.s, color: MB.inkFaint)
                }
                .frame(minHeight: MB.Space.touch + MB.Space.s)
                .contentShape(Rectangle())
            }
            .buttonStyle(MBRowButtonStyle())
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier(id)
        }
    }
}

struct MBFeedbackRow: View {
    var place: String
    @Environment(OnlineSession.self) private var online: OnlineSession?
    @State private var feedback: FeedbackModel?
    private let access = FeedbackAccess.shared

    var body: some View {
        if let online, access.canSend {
            Button {
                MBHaptics.play(.tick)
                feedback = FeedbackModel(service: online.service, device: FeedbackDevice.current(),
                                         screenshot: FeedbackScreenMemory.shared.take(), place: place)
            } label: {
                MBRow(title: "Send feedback", subtitle: "About this page", chevron: true,
                      leading: { MBIconView(.inbox, size: MB.Icon.m, color: MB.brass) }, trailing: { EmptyView() })
                    .contentShape(Rectangle())
            }
            .buttonStyle(MBRowButtonStyle())
            .accessibilityIdentifier("header-feedback")
            .mbFeedbackHost($feedback)
        }
    }
}
