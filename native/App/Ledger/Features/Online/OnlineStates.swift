import OnlineLogic
import SwiftUI

enum OnlineWords {
    static let loadFailed = "Could not load this. Check your connection and try again."

    static func friendly(_ error: Error) -> String {
        if let e = error as? OnlineError {
            switch e {
            case .offline: return ConflictVoice.transport(.offline).text
            case .timedOut: return ConflictVoice.transport(.timedOut).text
            case .busy: return ConflictVoice.transport(.busy).text
            default: if let text = e.errorDescription { return text }
            }
        }
        if error is URLError { return ConflictVoice.transport(.offline).text }
        return "That did not go through. Please try again."
    }
}

struct OnlineListState: View {
    enum Phase: Equatable { case loading, empty(String), failed(String) }
    var phase: Phase
    var seconds: Double = 8
    var retry: () -> Void = {}
    @State private var late = false

    var body: some View {
        switch phase {
        case .loading:
            if late {
                MBEmptyState(drawing: .error, title: OnlineWords.loadFailed, actionTitle: "Try again", action: { late = false; retry() })
            } else {
                VStack(spacing: MB.Space.m) {
                    MBSkeletonCard(kind: .row)
                    MBSkeletonCard(kind: .row)
                    MBSkeletonCard(kind: .row)
                }
                .padding(.horizontal, MB.Space.page)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Loading")
                .task(id: late) {
                    guard !late else { return }
                    try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
                    if !Task.isCancelled { late = true }
                }
            }
        case .empty(let text):
            EmptyState(glyph: Glyph.info, title: text)
        case .failed(let text):
            EmptyState(glyph: Glyph.cloud, title: text, actionTitle: "Try again", action: retry)
        }
    }
}
