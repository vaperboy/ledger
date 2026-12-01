import SwiftUI

struct MBLinkMark: View {
    var body: some View {
        switch OnlineLink.shared.quality {
        case .online: EmptyView()
        case .slow: MBStatusPill(text: "Slow", state: .tight).accessibilityLabel("Connection slow")
        case .offline: MBStatusPill(text: "Offline", state: .closed).accessibilityLabel("Offline")
        case .reconnecting: MBStatusPill(text: "Reconnecting", state: .live).accessibilityLabel("Reconnecting")
        }
    }
}

private struct MBOnlineModifier: ViewModifier {
    let updated: Date?
    let refresh: (() async -> Void)?

    func body(content: Content) -> some View {
        TimelineView(.periodic(from: .now, by: 30)) { context in
            let old = updated.map { context.date.timeIntervalSince($0) > 90 } ?? false
            let stale = old || OnlineLink.shared.quality != .online
            VStack(alignment: .leading, spacing: MB.Space.s) {
                if OnlineLink.shared.quality != .online { MBLinkMark() }
                if stale { MBStaleStamp(updated: updated) }
                content
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .modifier(MBRefreshModifier(refresh: refresh))
    }
}

private struct MBRefreshModifier: ViewModifier {
    let refresh: (() async -> Void)?

    func body(content: Content) -> some View {
        if let refresh { content.refreshable { await refresh() } } else { content }
    }
}

extension View {
    func mbOnline(updated: Date?, refresh: (() async -> Void)? = nil) -> some View {
        modifier(MBOnlineModifier(updated: updated, refresh: refresh))
    }
}
