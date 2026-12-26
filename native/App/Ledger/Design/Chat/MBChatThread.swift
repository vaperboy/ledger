import SwiftUI

struct MBChatThread: View {
    let messages: [MBChatMessage]
    var channel = "SECURE CHAT"
    var typing = false
    var animatesVote = true
    var trayUp = false
    var onPayChange: (String, Double) -> Void = { _, _ in }
    var onTap: () -> Void = {}

    @State private var awayFromEnd = false

    private let endID = "chat-end"

    private func gap(_ i: Int) -> CGFloat {
        guard i > 0 else { return 0 }
        let a = messages[i - 1]
        let b = messages[i]
        return a.kind == b.kind && a.sender?.name == b.sender?.name && (b.kind == .theirs || b.kind == .yours) ? 4 : 8
    }

    private func lastOfRun(_ i: Int) -> Bool {
        guard messages[i].kind == .theirs else { return false }
        guard i + 1 < messages.count else { return !typing }
        let next = messages[i + 1]
        return !(next.kind == .theirs && next.sender?.name == messages[i].sender?.name)
    }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(spacing: 0) {
                    Text(channel)
                        .mbText(.overline, color: MB.inkSoft)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 5)
                        .background(Capsule().fill(MB.well))
                        .overlay(Capsule().strokeBorder(MB.hair, lineWidth: MB.Stroke.hair))
                        .padding(.vertical, MB.Space.gutter)
                    ForEach(Array(messages.enumerated()), id: \.element.id) { (i: Int, m: MBChatMessage) in
                        MBChatRow(message: m, last: lastOfRun(i), animatesVote: animatesVote, onPayChange: onPayChange)
                            .padding(.top, gap(i))
                            .transition(.mbCard)
                    }
                    if typing {
                        MBChatTyping()
                            .padding(.top, 8)
                            .transition(.mbCard)
                    }
                    Color.clear.frame(height: MB.Space.l).id(endID)
                }
                .padding(.horizontal, MB.Space.page)
            }
            .scrollIndicators(.hidden)
            .onScrollPhaseChange { (_: ScrollPhase, phase: ScrollPhase, context: ScrollPhaseChangeContext) -> Void in
                guard phase == .idle else { return }
                let g: ScrollGeometry = context.geometry
                awayFromEnd = g.contentSize.height - (g.contentOffset.y + g.containerSize.height) > 80
            }
            .mask {
                VStack(spacing: 0) {
                    LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom).frame(height: 16)
                    Color.black
                    LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom).frame(height: 16)
                }
            }
            .clipped()
            .simultaneousGesture(TapGesture().onEnded { onTap() })
            .onScrollGeometryChange(for: CGFloat.self) { (g: ScrollGeometry) -> CGFloat in g.containerSize.height } action: { (_: CGFloat, _: CGFloat) in follow(proxy) }
            .onChange(of: messages.count) { follow(proxy) }
            .onChange(of: typing) { follow(proxy) }
            .onChange(of: trayUp) {
                awayFromEnd = false
                follow(proxy)
            }
            .onAppear { proxy.scrollTo(endID, anchor: .bottom) }
        }
    }

    private func follow(_ proxy: ScrollViewProxy) {
        guard !awayFromEnd else { return }
        withAnimation(MBMotion.enter) { proxy.scrollTo(endID, anchor: .bottom) }
    }
}

struct MBChatRow: View {
    let message: MBChatMessage
    var last = false
    var animatesVote = true
    var onPayChange: (String, Double) -> Void = { _, _ in }
    var onRetry: ((String) -> Void)? = nil

    var body: some View {
        switch message.kind {
        case .theirs, .yours, .system:
            MBChatBubble(message: message, showsBadge: last, onRetry: { onRetry?(message.id) })
        case .offer:
            if let offer = message.offer { MBChatOfferCard(offer: offer) }
        case .figures:
            MBChatFiguresCard(figures: message.figures)
        case .payTrack:
            if let track = message.payTrack { MBPayTalk(track: track) { (v: Double) -> Void in onPayChange(message.id, v) } }
        case .vote:
            if let vote = message.vote { MBChatVoteCard(vote: vote, animated: animatesVote) }
        }
    }
}
