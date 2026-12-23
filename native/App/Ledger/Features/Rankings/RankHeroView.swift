import SwiftUI
import UIKit

extension RankRowLine {
    var identity: PlayerIdentity {
        let worth: String? = showsFigure ? valueText : nil
        switch avatar {
        case .directory(let p): return PlayerIdentity(profile: p, worthText: worth, rank: rank)
        case .name(let n, let isYou): return PlayerIdentity(id: id, name: n, isYou: isYou, worthText: worth, rank: rank)
        }
    }
}

struct RankHeroView: View {
    let rank: Int?
    let count: Int
    let climbed: Int?
    let you: RankRowLine?
    let next: RankNext?
    let caption: String
    let tradingResult: Bool

    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.mbPalette) private var palette

    private static let numberSize: CGFloat = 150

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            Text(caption).mbText(.caption, color: MB.inkSoft)
            standing
            if let next { nextLine(next) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, MB.Space.stageSide)
        .padding(.bottom, MB.Space.page)
    }

    private var standing: some View {
        let layout: AnyLayout = type.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: MB.Space.s))
            : AnyLayout(HStackLayout(alignment: .lastTextBaseline, spacing: MB.Space.stageSide))
        return layout {
            if let rank { number(rank) }
            words
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("board-hero")
    }

    private func number(_ rank: Int) -> some View {
        Text("\(rank)")
            .font(MBFont.custom(size: Self.numberSize, weight: 800, figure: true, relativeTo: .largeTitle, type: .large,
                                family: palette.fonts.figure))
            .foregroundStyle(MBInk(MB.ink))
            .lineLimit(1)
            .minimumScaleFactor(0.3)
            .contentTransition(.numericText(value: Double(rank)))
            .accessibilityLabel("Place \(rank)")
    }

    private var headline: String {
        if rank == nil { return "Not placed" }
        if let climbed, climbed > 0 { return climbed == 1 ? "Up 1 place" : "Up \(climbed) places" }
        return count == 1 ? "of 1 player" : "of \(count) players"
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            Text(headline).mbText(.storyTitle).fixedSize(horizontal: false, vertical: true)
            if rank != nil, (climbed ?? 0) > 0 {
                Text(count == 1 ? "of 1 player" : "of \(count) players").mbText(.body, color: MB.inkSoft)
            }
            if let you {
                Text(you.valueText).mbText(.bigFigure, color: tradingResult ? MB.change(you.value) : MB.ink)
            }
        }
    }

    private func nextLine(_ next: RankNext) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            Text(next.line).mbText(.bodyStrong).fixedSize(horizontal: false, vertical: true)
            if let fraction = next.fraction { RankBar(fraction: fraction) }
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("board-next")
    }
}
