import SwiftUI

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
