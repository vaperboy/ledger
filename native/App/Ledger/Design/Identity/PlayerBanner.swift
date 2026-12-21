import SwiftUI
import GameCore
import Simulation
import Countries

struct PlayerBanner: View {
    let summary: MBFounderCard.Summary
    var rankPosition: Int? = nil
    var backdrop: FounderBackdrop? = nil
    var flair: SeasonReward? = nil
    var badges: [String] = []
    var badgeTexts: [String] = []
    var supporter = false
    var foundersEdition = false
    var hallOfFame = false
    var levelProgress: Double? = nil
    var onName: (() -> Void)? = nil

    @State private var currency: Currency?

    private let avatarSize: CGFloat = 80

    static func identityLine(level: Int?, country: String) -> String {
        var parts: [String] = []
        if let level {
            parts.append("Lv \(level)")
            parts.append(PlayerRanks.rank(level: level).title)
        }
        if !country.isEmpty { parts.append(country) }
        return parts.joined(separator: " \u{00B7} ")
    }

    private var line: String { Self.identityLine(level: summary.level, country: summary.country) }

    private var hasBadges: Bool {
        !PlayerBadgeLine.isEmpty(hallOfFame: hallOfFame, supporter: supporter, badges: badges, badgeTexts: badgeTexts)
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous)
        HStack(alignment: .center, spacing: MB.Space.l) {
            portrait
            VStack(alignment: .leading, spacing: MB.Space.xs) {
                HStack(spacing: MB.Space.xs) {
                    nameLabel
                    if let flair { FlairMark(reward: flair, size: 30).accessibilityIdentifier("card-flair") }
                }
                if hasBadges {
                    PlayerBadgeLine(hallOfFame: hallOfFame, supporter: supporter, badges: badges, badgeTexts: badgeTexts)
                }
                if !line.isEmpty {
                    Text(line).mbText(.caption, color: MB.inkSoft).lineLimit(2).fixedSize(horizontal: false, vertical: true)
                }
                standing
            }
            Spacer(minLength: 0)
        }
        .padding(MB.Space.l)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background { backdropLayer }
        .background(MB.cardFill)
        .clipShape(shape)
        .overlay(shape.strokeBorder(MB.cardHair, lineWidth: MB.Stroke.hair))
        .overlay(alignment: .topTrailing) {
            if foundersEdition {
                MBSeal(text: "Founder").padding(MB.Space.m)
            }
        }
        .accessibilityElement(children: onName == nil ? .ignore : .contain)
        .accessibilityLabel(spoken)
        .task(id: summary.currencyCode) { currency = MBFounderCard.currency(for: summary.currencyCode) }
    }

    @ViewBuilder private var standing: some View {
        if summary.netWorth != nil || rankPosition != nil {
            HStack(alignment: .firstTextBaseline, spacing: MB.Space.s) {
                if let worth = summary.netWorth, let currency {
                    MBMoney(amount: worth, currency: currency, role: .cardFigure).fixedSize()
                }
                if let rankPosition {
                    Text("Rank #\(rankPosition)").mbText(.caption, color: MB.brass).fixedSize()
                        .accessibilityIdentifier("player-rank-position")
                }
            }
        }
    }

    @ViewBuilder private var backdropLayer: some View {
        if let backdrop {
            ZStack {
                switch backdrop {
                case .picture(let r): BackdropFill(reward: r, scrim: 0)
                case .card(let d): CardFace(def: d, radius: 0, live: true)
                }
                LinearGradient(stops: [.init(color: MB.shadowInk.opacity(0.62), location: 0), .init(color: MB.shadowInk.opacity(0.28), location: 0.6),
                                       .init(color: .clear, location: 1)], startPoint: .leading, endPoint: .trailing)
            }
            .allowsHitTesting(false)
        }
    }

    @ViewBuilder private var nameLabel: some View {
        let text = Text(summary.name).mbText(.screenTitle).lineLimit(1)
        if let onName {
            Button { MBHaptics.play(.tick); onName() } label: { text.frame(minHeight: 44).contentShape(Rectangle()) }
                .buttonStyle(MBPressStyle())
                .accessibilityLabel(summary.name + ", rename")
                .accessibilityIdentifier("rename-" + summary.name)
        } else {
            text
        }
    }

    private var portrait: some View {
        Group {
            if let look = summary.look {
                AvatarHead(look: look, size: avatarSize)
                    .clipShape(Circle())
                    .overlay { if let levelProgress { ring(levelProgress) } }
            } else {
                Circle().strokeBorder(MB.hair, lineWidth: MB.Stroke.hair)
            }
        }
        .frame(width: avatarSize, height: avatarSize)
        .accessibilityHidden(true)
    }

    private func ring(_ progress: Double) -> some View {
        let shown: Double = min(max(progress.isFinite ? progress : 0, 0), 1)
        return ZStack {
            Circle().strokeBorder(MB.brassHi.opacity(0.16), lineWidth: MB.Stroke.rim)
            Circle().inset(by: MB.Stroke.rim / 2)
                .trim(from: 0, to: shown)
                .stroke(MB.brassHi, style: StrokeStyle(lineWidth: MB.Stroke.rim, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
    }

    private var spoken: String {
        var text: String = summary.name
        if !line.isEmpty { text += ", " + line }
        if let worth = summary.netWorth, let currency { text += ", net worth " + currency.compact(worth) }
        if let rankPosition { text += ", rank \(rankPosition)" }
        return text
    }
}
