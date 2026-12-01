import SwiftUI

// Skeleton kind matches the real card: .strip for rows, .half for tiles, .wide for lots.
// A first load shows the skeleton only after 150 ms and a refresh never shows it.
// Pull to refresh comes from mbOnline(refresh:); the empty text is the screen's own sentence.
// A failed read says what failed, then the cause: "Could not load auctions." "Check your connection and try again."
enum OnlineScreenPhase<Value: Equatable>: Equatable {
    case loading
    case ready(Value, updated: Date)
    case empty(String)
    case failed(String, stale: Value?, updated: Date?)
}

struct OnlineSkeletonList: View {
    var kind: MBSkeletonKind = .strip
    var count = 3
    @State private var armed = false

    var body: some View {
        Group {
            if armed {
                VStack(spacing: MB.Space.m) {
                    ForEach(0..<min(max(count, 2), 3), id: \.self) { _ in MBSkeletonCard(kind: kind) }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Loading")
            }
        }
        .task {
            try? await Task.sleep(nanoseconds: 150_000_000)
            if !Task.isCancelled { armed = true }
        }
    }
}

struct OnlineScreenBody<Value: Equatable, Content: View>: View {
    let phase: OnlineScreenPhase<Value>
    var skeleton: MBSkeletonKind = .strip
    var skeletonCount = 3
    var emptyDrawing: MBEmptyDrawing = .nothingYet
    var retry: () -> Void = {}
    @ViewBuilder let content: (Value) -> Content

    @State private var armed = false

    private var isLoading: Bool {
        if case .loading = phase { return true }
        return false
    }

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
                        Text(text)
                            .font(.caption)
                            .foregroundStyle(MB.inkFaint)
                        content(stale)
                    }
                } else {
                    MBEmptyState(drawing: .error, title: text, actionTitle: "Try again", action: retry, kind: .error)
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
