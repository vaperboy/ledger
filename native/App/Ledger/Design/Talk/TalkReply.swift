import SwiftUI
import GameCore

struct TalkReply: View {
    let model: TalkModel
    var scrolls = true
    var onRetry: ((String) -> Void)? = nil
    @State private var expanded = false

    @ViewBuilder var body: some View {
        if scrolls {
            ScrollView { column }
                .scrollIndicators(.hidden)
                .scrollBounceBehavior(.basedOnSize)
                .accessibilityIdentifier("talk-reply")
        } else {
            column
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("talk-reply")
        }
    }

    private var column: some View {
        let turn: TalkTurn = model.turn
        return VStack(spacing: MB.Space.gutter) {
            Text(model.kind.channel)
                .mbText(.overline, color: MB.inkSoft)
                .padding(.horizontal, 12)
                .padding(.vertical, 5)
                .background(Capsule().fill(MBInk(MB.well)))
                .overlay(Capsule().strokeBorder(MBInk(MB.hair), lineWidth: MB.Stroke.hair))
            if !turn.earlier.isEmpty { earlier(turn.earlier) }
            if let reply = turn.reply {
                MBChatRow(message: reply, last: true)
                    .id(reply.id)
                    .transition(.mbCard)
            }
            ForEach(turn.attachments) { (m: MBChatMessage) in
                MBChatRow(message: m, animatesVote: false, onRetry: onRetry)
                    .transition(.mbCard)
            }
            if let echo = turn.echo { MBChatRow(message: echo, onRetry: onRetry) }
            if turn.reply == nil && turn.echo == nil && turn.attachments.isEmpty {
                Text("Nothing said yet").mbText(.caption, color: MB.inkFaint)
            }
        }
        .padding(.horizontal, MB.Space.page)
        .padding(.bottom, MB.Space.l)
        .animation(MBMotion.enter, value: turn.reply?.id)
    }

    private func earlier(_ list: [MBChatMessage]) -> some View {
        VStack(spacing: MB.Space.gutter) {
            Button { withAnimation(MBMotion.enter) { expanded.toggle() } } label: {
                HStack(spacing: MB.Space.s) {
                    Text(expanded ? "Hide earlier messages" : "\(list.count) earlier \(list.count == 1 ? "message" : "messages")")
                        .mbText(.buttonS, color: MB.brass)
                    MBIconView(.chevron, size: MB.Icon.s, color: MB.brass)
                        .rotationEffect(.degrees(expanded ? -90 : 90))
                }
                .padding(.horizontal, MB.Space.m)
                .frame(minHeight: MB.Space.touch)
                .overlay(Capsule().strokeBorder(MBInk(MB.brass).opacity(0.6), lineWidth: MB.Stroke.hair).padding(.vertical, MB.Space.snug))
                .contentShape(Capsule())
            }
            .buttonStyle(MBTouchPressStyle())
            .accessibilityLabel(expanded ? "Hide earlier messages" : "\(list.count) earlier messages")
            .accessibilityIdentifier("talk-earlier")
            if expanded {
                ForEach(list) { (m: MBChatMessage) in
                    MBChatRow(message: m, last: m.kind == .theirs, animatesVote: false, onRetry: onRetry)
                }
            }
        }
    }
}
