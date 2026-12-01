import SwiftUI

struct MBLinkMark: View {
    @Environment(\.mbMotion) private var motion
    @State private var pulse = false

    private var quality: LinkQuality { OnlineLink.shared.quality }

    var body: some View {
        Group {
            switch quality {
            case .online:
                EmptyView()
            case .slow:
                pill("Slow", .tight, "Connection: slow")
            case .offline:
                pill("Offline", .closed, "Connection: offline. It reconnects by itself.")
            case .reconnecting:
                pill("Reconnecting", .live, "Connection: reconnecting")
                    .opacity(motion.decorates ? (pulse ? 0.55 : 1) : 1)
                    .onAppear {
                        guard motion.decorates else { return }
                        withAnimation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true)) { pulse = true }
                    }
                    .onDisappear { pulse = false }
            }
        }
        .transition(motion.reduceMotion ? .opacity : .asymmetric(
            insertion: .scale(scale: 0.92).combined(with: .opacity),
            removal: .opacity))
        .animation(quality == .online ? MBMotion.exit : MBMotion.enter, value: quality)
    }

    private func pill(_ text: String, _ state: MBStatusPill.State, _ label: String) -> some View {
        MBStatusPill(text: text, state: state)
            .frame(height: 22)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(label)
            .accessibilityIdentifier("link-mark")
    }
}

struct MBStaleStamp: View {
    let updated: Date?

    var body: some View {
        Group {
            if let updated {
                Text("Updated \(updated, format: .relative(presentation: .named))")
            } else {
                Text("Not updated yet")
            }
        }
        .mbText(.caption, color: MB.inkSoft)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, MB.Space.page)
        .padding(.vertical, 4)
    }
}

private struct MBOnlineModifier: ViewModifier {
    let updated: Date?
    let refresh: (() async -> Void)?

    private var stale: Bool {
        OnlineLink.shared.quality != .online || updated.map { Date().timeIntervalSince($0) > 90 } ?? false
    }

    @ViewBuilder func body(content: Content) -> some View {
        let base = content
            .safeAreaInset(edge: .top, spacing: 0) {
                if stale { MBStaleStamp(updated: updated) }
            }
            .overlay(alignment: .topTrailing) {
                MBLinkMark()
                    .padding(.top, 6)
                    .padding(.trailing, MB.Space.page)
            }
        if let refresh {
            base.refreshable { await refresh() }
        } else {
            base
        }
    }
}

extension View {
    func mbOnline(updated: Date?, refresh: (() async -> Void)? = nil) -> some View {
        modifier(MBOnlineModifier(updated: updated, refresh: refresh))
    }
}
