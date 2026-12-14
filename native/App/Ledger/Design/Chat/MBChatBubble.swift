import SwiftUI

private func bubbleShape(nearTrailing: Bool) -> UnevenRoundedRectangle {
    UnevenRoundedRectangle(
        topLeadingRadius: 18,
        bottomLeadingRadius: nearTrailing ? 18 : 6,
        bottomTrailingRadius: nearTrailing ? 6 : 18,
        topTrailingRadius: 18,
        style: .continuous
    )
}

private struct ShareWidth: Layout {
    var share: CGFloat
    var trailing: Bool

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let child = subviews.first else { return .zero }
        let width: CGFloat = proposal.width ?? 320
        let size = child.sizeThatFits(ProposedViewSize(width: width * share, height: nil))
        return CGSize(width: width, height: size.height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard let child = subviews.first else { return }
        let size = child.sizeThatFits(ProposedViewSize(width: bounds.width * share, height: nil))
        let x: CGFloat = trailing ? bounds.maxX - size.width : bounds.minX
        child.place(at: CGPoint(x: x, y: bounds.minY), anchor: .topLeading, proposal: ProposedViewSize(size))
    }
}

struct MBChatBubble: View {
    let message: MBChatMessage
    var showsBadge = false
    var onRetry: (() -> Void)? = nil

    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .caption) private var badgeSize: CGFloat = 24

    private var share: CGFloat { typeSize.isAccessibilitySize ? 0.88 : 0.78 }

    var body: some View {
        switch message.kind {
        case .theirs: theirs
        case .yours: yours
        default: system
        }
    }

    private var theirs: some View {
        ShareWidth(share: share, trailing: false) {
            VStack(alignment: .leading, spacing: 4) {
                if let name = message.sender?.name {
                    Text(name).mbText(.caption, color: MB.brass).fontWeight(.semibold)
                }
                Text(message.text)
                    .mbText(.body, color: MB.ink)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                    .background(MBCardFill(shape: bubbleShape(nearTrailing: false)))
                    .overlay(bubbleShape(nearTrailing: false).strokeBorder(MB.cardHair, lineWidth: MB.Stroke.hair))
            }
        }
        .padding(.leading, 30)
        .overlay(alignment: .bottomLeading) {
            if showsBadge { badge }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(message.sender?.name ?? "Them") says: \(message.text)")
    }

    @ViewBuilder private var badge: some View {
        if message.sender?.isManager == true {
            MBPortrait(manager: message.sender?.managerMood ?? .happy, lively: false, size: .xs)
        } else {
            initialBadge
        }
    }

    private var initialBadge: some View {
        Text(message.sender?.initial ?? "")
            .mbText(.caption, color: MB.brass).fontWeight(.bold)
            .frame(width: badgeSize, height: badgeSize)
            .background(Circle().fill(MB.portraitWell))
            .overlay(Circle().strokeBorder(MB.brass.opacity(0.4), lineWidth: 1.5))
    }

    private var yours: some View {
        VStack(alignment: .trailing, spacing: 4) {
            ShareWidth(share: share, trailing: true) {
                Text(message.text)
                    .mbText(.body, color: MB.ink)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                    .background(bubbleShape(nearTrailing: true).fill(MB.buttonTintSoft))
                    .overlay(bubbleShape(nearTrailing: true).strokeBorder(MB.brass, lineWidth: 1.5))
                    .opacity(message.delivery == .sending ? 0.6 : 1)
            }
            if message.delivery == .failed {
                Button { onRetry?() } label: {
                    Text("Not sent. Tap to retry").mbText(.micro, color: MB.loss)
                }
                .buttonStyle(.plain)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("You said: \(message.text)")
    }

    private var system: some View {
        let short: Bool = message.text.count <= 28
        return HStack(spacing: 10) {
            if short { MBHairline() }
            Text(message.text)
                .mbText(.caption, color: MB.inkFaint)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity)
            if short { MBHairline() }
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Notice: \(message.text)")
        .accessibilityIdentifier("chat-system-line")
    }
}
