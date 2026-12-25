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
    var oneLine: Bool = false
    @Environment(OnlineSession.self) private var online: OnlineSession?
    @State private var feedback: FeedbackModel?
    private let access = FeedbackAccess.shared

    var body: some View {
        if let online, access.canSend {
            row(online)
                .mbFeedbackHost($feedback)
        }
    }

    @ViewBuilder private func row(_ online: OnlineSession) -> some View {
        if oneLine {
            MBMoreRow(icon: .feedback, title: "Send feedback", value: "About this page", id: "header-feedback") { open(online) }
        } else {
            Button {
                MBHaptics.play(.tick)
                open(online)
            } label: {
                MBRow(title: "Send feedback", subtitle: "About this page", chevron: true,
                      leading: { MBIconView(.inbox, size: MB.Icon.m, color: MB.brass) }, trailing: { EmptyView() })
                    .contentShape(Rectangle())
            }
            .buttonStyle(MBRowButtonStyle())
            .accessibilityIdentifier("header-feedback")
        }
    }

    private func open(_ online: OnlineSession) {
        feedback = FeedbackModel(service: online.service, device: FeedbackDevice.current(),
                                 screenshot: FeedbackScreenMemory.shared.take(), place: place)
    }
}

struct MBMoreRow: View {
    var icon: MBIcon
    var title: String
    var value: String = ""
    var warning: Bool = false
    var id: String
    var action: () -> Void

    var body: some View {
        Button { MBHaptics.play(.select); action() } label: {
            HStack(spacing: MB.Space.m) {
                MBIconView(icon, size: MB.Icon.m, color: MB.brass)
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: MB.Space.s) {
                        Text(title).mbText(.name, color: MB.ink).lineLimit(1)
                        Spacer(minLength: MB.Space.s)
                        Text(value).mbText(.caption, color: warning ? MB.caution : MB.inkSoft).lineLimit(1)
                    }
                    VStack(alignment: .leading, spacing: MB.Space.xxs) {
                        Text(title).mbText(.name, color: MB.ink).fixedSize(horizontal: false, vertical: true)
                        if !value.isEmpty { Text(value).mbText(.caption, color: warning ? MB.caution : MB.inkSoft).fixedSize(horizontal: false, vertical: true) }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                MBIconView(.chevron, size: MB.Icon.s, color: MB.inkFaint)
            }
            .padding(.vertical, MB.Space.xs)
            .frame(maxWidth: .infinity, minHeight: MB.Space.touch + MB.Space.s, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(MBRowButtonStyle())
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(id)
    }
}
