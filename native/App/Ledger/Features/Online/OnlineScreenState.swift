import SwiftUI

enum OnlineScreenPhase<Value: Equatable>: Equatable {
    case loading
    case ready(Value, updated: Date)
    case empty(String)
    case failed(String, stale: Value?, updated: Date?)
}

struct OnlineScreenBody<Value: Equatable, Content: View>: View {
    let phase: OnlineScreenPhase<Value>
    var skeleton: MBGridItem.Kind = .strip
    var skeletonCount = 3
    var emptyDrawing: MBIcon = .emptyTray
    var retry: () -> Void = {}
    @ViewBuilder let content: (Value) -> Content

    @State private var armed = false

    private var isLoading: Bool {
        if case .loading = phase { return true }
        return false
    }

    static func failureWords(_ text: String, hasStale: Bool) -> String { hasStale ? OnlineWords.listMayBeOld : text }

    var body: some View {
        Group {
            switch phase {
            case .loading:
                if armed {
                    VStack(spacing: MB.Space.m) {
                        ForEach(0..<min(max(skeletonCount, 2), 3), id: \.self) { _ in
                            MBSkeletonCard(kind: skeleton)
                        }
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Loading")
                }
            case .ready(let value, _):
                content(value)
            case .empty(let text):
                MBEmptyState(drawing: emptyDrawing, title: text)
            case .failed(let text, let stale, let updated):
                if let stale {
                    VStack(alignment: .leading, spacing: MB.Space.s) {
                        MBStaleStamp(updated: updated)
                        MBStatusPill(text: "Could not refresh", state: .tight)
                        Text(Self.failureWords(text, hasStale: true))
                            .mbText(.caption, color: MB.inkFaint)
                        Button("Try again", action: retry)
                            .buttonStyle(MBSecondaryButtonStyle(size: .compact))
                            .accessibilityIdentifier("online-retry")
                        content(stale)
                    }
                } else {
                    MBEmptyState.error(title: text, retry: retry)
                }
            }
        }
        .animation(MBMotion.base(.fade), value: phase)
        .task(id: isLoading) {
            armed = false
            guard isLoading else { return }
            try? await Task.sleep(nanoseconds: 150_000_000)
            if !Task.isCancelled { armed = true }
        }
    }
}
