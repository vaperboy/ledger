import SwiftUI
import UIKit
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
    var open = false

    @State private var currency: Currency?
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.mbPalette) private var palette
    @Environment(\.mbAccent) private var accent

    private var avatarWidth: CGFloat { type.isAccessibilitySize ? 200 : 300 }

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

    private var radius: CGFloat { palette.isPhone ? palette.look.radii.card : MB.Radius.card }

    private var panelShape: UnevenRoundedRectangle {
        UnevenRoundedRectangle(topLeadingRadius: radius, bottomLeadingRadius: open ? 0 : radius,
                               bottomTrailingRadius: open ? 0 : radius, topTrailingRadius: radius, style: .continuous)
    }

    var body: some View {
        VStack(spacing: 0) {
            stage
            panel
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: onName == nil ? .ignore : .contain)
        .accessibilityLabel(spoken)
        .task(id: summary.currencyCode) { currency = MBFounderCard.currency(for: summary.currencyCode) }
    }

    private var stage: some View {
        portrait
            .frame(maxWidth: .infinity)
            .padding(.top, MB.Space.s)
            .background { backdropLayer }
            .clipped()
            .overlay(alignment: .topTrailing) {
                if foundersEdition {
                    MBSeal(text: "Founder").padding(MB.Space.m)
                }
            }
    }

    private var panel: some View {
        words
            .padding(MB.Space.stageSide)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(palette.isPhone ? palette.look.panel.ground : MB.cardFill, in: panelShape)
            .mbPhoneStyle(palette.isPhone ? palette.look.panel : nil)
    }

    private var words: some View {
        PlayerBannerWords(name: summary.name, line: line, onName: onName, flair: flair, rankPosition: rankPosition,
                          worth: summary.netWorth, currency: currency, levelProgress: levelProgress,
                          hallOfFame: hallOfFame, supporter: supporter, badges: badges, badgeTexts: badgeTexts, hasBadges: hasBadges)
    }

    @ViewBuilder private var backdropLayer: some View {
        if let backdrop {
            Group {
                switch backdrop {
                case .picture(let r): BackdropFill(reward: r, scrim: 0)
                case .card(let d): CardFace(def: d, radius: 0, live: true)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
            .allowsHitTesting(false)
        }
    }

    private var portrait: some View {
        Group {
            if let look = summary.look {
                HalfBodyAvatar(look: look, width: avatarWidth)
            } else {
                Circle().strokeBorder(MBInk(MB.hair), lineWidth: MB.Stroke.hair)
                    .frame(width: avatarWidth / 2, height: avatarWidth / 2)
            }
        }
        .accessibilityHidden(true)
    }

    private var spoken: String {
        var text: String = summary.name
        if !line.isEmpty { text += ", " + line }
        if let worth = summary.netWorth, let currency { text += ", net worth " + currency.compact(worth) }
        if let rankPosition { text += ", rank \(rankPosition)" }
        return text
    }
}

private struct PlayerBannerWords: View {
    let name: String
    let line: String
    let onName: (() -> Void)?
    let flair: SeasonReward?
    let rankPosition: Int?
    let worth: Double?
    let currency: Currency?
    let levelProgress: Double?
    let hallOfFame: Bool
    let supporter: Bool
    let badges: [String]
    let badgeTexts: [String]
    let hasBadges: Bool

    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.mbPalette) private var palette
    @Environment(\.mbAccent) private var accent

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            HStack(spacing: MB.Space.xs) {
                nameLabel
                if let flair { FlairMark(reward: flair, size: 30).accessibilityIdentifier("card-flair") }
            }
            if !line.isEmpty {
                Text(line).mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            }
            if hasBadges {
                PlayerBadgeLine(hallOfFame: hallOfFame, supporter: supporter, badges: badges, badgeTexts: badgeTexts)
            }
            standing
            if let levelProgress { bar(levelProgress) }
        }
    }

    private var title: some View {
        Text(name)
            .font(MBFont.custom(size: 40, weight: 800, figure: false, relativeTo: .largeTitle, type: type, family: palette.fonts.title))
            .foregroundStyle(MBInk(MB.ink))
            .fixedSize(horizontal: false, vertical: true)
            .multilineTextAlignment(.leading)
    }

    @ViewBuilder private var nameLabel: some View {
        if let onName {
            Button { MBHaptics.play(.tick); onName() } label: { title.frame(minHeight: MB.Space.touch).contentShape(Rectangle()) }
                .buttonStyle(MBPressStyle())
                .accessibilityLabel(name + ", rename")
                .accessibilityIdentifier("rename-" + name)
        } else {
            title
        }
    }

    @ViewBuilder private var standing: some View {
        if worth != nil || rankPosition != nil {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: MB.Space.s) { standingParts }
                VStack(alignment: .leading, spacing: MB.Space.xxs) { standingParts }
            }
        }
    }

    @ViewBuilder private var standingParts: some View {
        if let worth, let currency {
            MBMoney(amount: worth, currency: currency, role: .cardFigure).fixedSize()
        }
        if let rankPosition {
            Text("Rank #\(rankPosition)").mbText(.caption, color: MB.brass).fixedSize()
                .accessibilityIdentifier("player-rank-position")
        }
    }

    private func bar(_ progress: Double) -> some View {
        let shown: CGFloat = CGFloat(min(max(progress.isFinite ? progress : 0, 0), 1))
        return Capsule().fill(palette.track)
            .frame(height: MB.Space.s)
            .overlay(alignment: .leading) {
                GeometryReader { (geo: GeometryProxy) in
                    Capsule().fill(palette.ink(MB.brass, accent)).frame(width: geo.size.width * shown)
                }
            }
            .accessibilityHidden(true)
    }
}
