import SwiftUI

struct FeedbackHeaderButton: View {
    let place: String
    @Binding var model: FeedbackModel?
    @Environment(OnlineSession.self) private var online: OnlineSession?
    private let access = FeedbackAccess.shared

    var body: some View {
        if let online, access.canSend {
            MBHeaderMenuButton(help: MBHeaderHelp.feedback, onFeedback: {
                model = FeedbackModel(service: online.service, device: FeedbackDevice.current(), screenshot: FeedbackScreenMemory.shared.take(), place: place)
            }, feedbackOnly: true)
        }
    }
}

private struct FeedbackHost: ViewModifier {
    @Binding var model: FeedbackModel?
    @Environment(GameStore.self) private var store: GameStore?
    @Environment(OnlineSession.self) private var online: OnlineSession?
    private let access = FeedbackAccess.shared

    func body(content: Content) -> some View {
        content
            .task(id: online?.isSignedIn ?? false) {
                guard let online, online.isSignedIn else { return }
                await access.refreshIfNeeded(using: online.service)
            }
            .mbSheet(item: $model, title: { _ in "Send feedback" }, detent: .page) { (m: FeedbackModel) in
                FeedbackSheet(model: m, onSent: { store?.tell("", "Feedback sent. Thank you.", tone: "good") })
            }
    }
}

extension View {
    func mbFeedbackHost(_ model: Binding<FeedbackModel?>) -> some View {
        modifier(FeedbackHost(model: model))
    }
}
