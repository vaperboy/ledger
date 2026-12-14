import Foundation
import Observation

@MainActor @Observable
final class FeedbackModel: Identifiable {
    let id = UUID()
    var kind: FeedbackKind = .bug
    var text = ""
    var failure: String?
    private(set) var screenshot: Data?
    private(set) var sending = false
    private(set) var sent = false

    let device: FeedbackDevice
    let place: String
    @ObservationIgnored private let service: any FeedbackService

    init(service: any FeedbackService, device: FeedbackDevice, screenshot: Data?, place: String = "") {
        self.service = service
        self.place = FeedbackPlace.label(title: place)
        self.device = device
        self.screenshot = screenshot
    }

    var draft: FeedbackDraft { FeedbackDraft(kind: kind, text: text, screenshot: screenshot, device: device, place: place) }
    var canSend: Bool { draft.isReady && !sending && !sent }
    var remaining: Int { FeedbackDraft.textLimit - text.count }

    func removeScreenshot() { screenshot = nil }

    @discardableResult
    func send() async -> Bool {
        guard canSend else { return false }
        sending = true
        failure = nil
        defer { sending = false }
        do {
            try await service.submitFeedback(draft)
            sent = true
            return true
        } catch {
            failure = OnlineWords.friendly(error)
            return false
        }
    }
}
