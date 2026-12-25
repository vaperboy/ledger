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
    let moved: Int?
    let you: RankRowLine?
    let next: RankNext?
    let caption: String
    let tradingResult: Bool
    var join: String? = nil

    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.mbPalette) private var palette

    private static let numberSize: CGFloat = 88

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            RankCaptionRow(caption: caption)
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

    private var total: String { count == 1 ? "of 1 player" : "of \(count) players" }

    private var words: some View {
        VStack(alignment: .leading, spacing: MB.Space.xxs) {
            Text(rank == nil ? join ?? "Not placed" : RankWeek.words(moved, count: count))
                .mbText(.momentTitle)
                .fixedSize(horizontal: false, vertical: true)
            if rank != nil, moved != nil {
                Text(total).mbText(.body, color: MB.inkSoft)
            }
            if let you {
                Text(you.valueText).mbText(.bigFigure, color: tradingResult ? MB.change(you.value) : MB.ink)
            }
        }
    }

    private func nextLine(_ next: RankNext) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text(next.line).mbText(.bodyStrong).fixedSize(horizontal: false, vertical: true)
            if let fraction = next.fraction { RankBar(fraction: fraction, height: MB.Space.s) }
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("board-next")
    }
}
