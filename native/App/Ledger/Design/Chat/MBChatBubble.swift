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

enum MBPartyMark: Equatable {
    case face(MBArtKey)
    case player(MBTalkPlayer)
    case crest(MBArtKey)
    case icon(MBIcon)
    case initial(String)
    case nobody

    static func of(_ party: MBTalkParty?) -> MBPartyMark {
        guard let party else { return .nobody }
        if let face = party.face { return .face(face) }
        if let player = party.player { return .player(player) }
        if let crest = party.crest { return .crest(crest) }
        if let icon = party.icon { return .icon(icon) }
        return party.initial.isEmpty ? .nobody : .initial(party.initial)
    }
}

struct MBChatBubble: View {
    let message: MBChatMessage
    var showsBadge = false
    var onRetry: (() -> Void)? = nil

    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .caption) private var badgeSize: CGFloat = 24

    private var share: CGFloat { typeSize.isAccessibilitySize ? 0.88 : 0.78 }

    static func deliveryWords(_ delivery: MBChatMessage.Delivery) -> String? {
        switch delivery {
        case .sending: return "Sending"
        case .local: return "Waiting for a connection"
        case .failed: return "Not sent. Tap to retry"
        case .sent: return nil
        }
    }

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
        let name: String = message.sender?.name ?? ""
        switch MBPartyMark.of(message.sender) {
        case .face(let key):
            MBPortrait(face: key, name: name, mood: nil, size: .xs, label: name, ring: .none)
        case .player(let p):
            PlayerFace(identity: PlayerIdentity(id: p.seed, name: p.seed, isYou: false,
                                                face: .seeded(colour: p.colour, seed: p.seed, look: p.look), lookCode: p.look), size: badgeSize)
        case .crest(let art):
            CompanyCrest(art: art, size: .s44, label: name)
                .scaleEffect(badgeSize / 44)
                .frame(width: badgeSize, height: badgeSize)
        case .icon(let icon):
            MBIconView(icon, size: badgeSize * 0.6, color: MB.brass)
                .frame(width: badgeSize, height: badgeSize)
                .background(Circle().fill(MB.well))
        case .initial(let letter):
            Text(letter)
                .mbText(.caption, color: MB.brass).fontWeight(.bold)
                .frame(width: badgeSize, height: badgeSize)
                .background(Circle().fill(MB.well))
                .overlay(Circle().strokeBorder(MB.brass.opacity(0.4), lineWidth: 1.5))
        case .nobody:
            EmptyView()
        }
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
                    .opacity(message.delivery == .sending || message.delivery == .local ? 0.6 : 1)
            }
            if message.delivery == .failed, let words = Self.deliveryWords(message.delivery) {
                Button { onRetry?() } label: {
                    Text(words).mbText(.micro, color: MB.loss)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("chat-retry")
            } else if let words = Self.deliveryWords(message.delivery) {
                Text(words).mbText(.micro, color: MB.inkSoft)
            } else if let receipt = message.receipt {
                Text(receipt).mbText(.micro, color: MB.inkSoft)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("You said: \(message.text)" + ((Self.deliveryWords(message.delivery) ?? message.receipt).map { ". " + $0 } ?? ""))
        .accessibilityAction { if message.delivery == .failed { onRetry?() } }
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
