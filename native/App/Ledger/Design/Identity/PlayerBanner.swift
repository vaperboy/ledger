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
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.mbPalette) private var palette
    @Environment(\.mbAccent) private var accent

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
        let shape = RoundedRectangle(cornerRadius: palette.isPhone ? palette.look.radii.card : MB.Radius.card, style: .continuous)
        let layout: AnyLayout = type.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: MB.Space.m))
            : AnyLayout(HStackLayout(alignment: .center, spacing: MB.Space.l))
        layout {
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
            if !type.isAccessibilitySize { Spacer(minLength: 0) }
        }
        .padding(MB.Space.l)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background { backdropLayer }
        .background(palette.isPhone ? palette.surface : MB.cardFill)
        .mbOverPicture(backdrop != nil)
        .clipShape(shape)
        .overlay(shape.strokeBorder(palette.isPhone ? palette.edge : MB.cardHair, lineWidth: MB.Stroke.hair))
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
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: MB.Space.s) { standingParts }
                VStack(alignment: .leading, spacing: MB.Space.xxs) { standingParts }
            }
        }
    }

    @ViewBuilder private var standingParts: some View {
        if let worth = summary.netWorth, let currency {
            MBMoney(amount: worth, currency: currency, role: .cardFigure).fixedSize()
        }
        if let rankPosition {
            Text("Rank #\(rankPosition)").mbText(.caption, color: MB.brass).fixedSize()
                .accessibilityIdentifier("player-rank-position")
        }
    }

    @ViewBuilder private var backdropLayer: some View {
        if let backdrop {
            ZStack {
                switch backdrop {
                case .picture(let r): BackdropFill(reward: r, scrim: 0)
                case .card(let d): CardFace(def: d, radius: 0, live: true)
                }
                MBTextScrim(edge: .leading, fade: MB.Space.xxl * 2)
            }
            .allowsHitTesting(false)
        }
    }

    @ViewBuilder private var nameLabel: some View {
        let text = Text(summary.name).mbText(.screenTitle).lineLimit(type.isAccessibilitySize ? nil : 1)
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
                Circle().strokeBorder(MBInk(MB.hair), lineWidth: MB.Stroke.hair)
            }
        }
        .frame(width: avatarSize, height: avatarSize)
        .accessibilityHidden(true)
    }

    private func ring(_ progress: Double) -> some View {
        let shown: Double = min(max(progress.isFinite ? progress : 0, 0), 1)
        let tint: Color = palette.ink(MB.brassHi, accent)
        return ZStack {
            Circle().strokeBorder(tint.opacity(0.16), lineWidth: MB.Stroke.rim)
            Circle().inset(by: MB.Stroke.rim / 2)
                .trim(from: 0, to: shown)
                .stroke(tint, style: StrokeStyle(lineWidth: MB.Stroke.rim, lineCap: .round))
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
