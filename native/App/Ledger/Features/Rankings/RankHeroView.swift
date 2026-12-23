import SwiftUI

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
    let label: String
    let rank: Int?
    let count: Int
    let you: RankRowLine?
    let scopeLine: String
    let tradingResult: Bool

    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        let layout: AnyLayout = type.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: MB.Space.m))
            : AnyLayout(HStackLayout(alignment: .center, spacing: MB.Space.l))
        layout {
            words.frame(maxWidth: .infinity, alignment: .leading)
            if let you { PlayerFace(identity: you.identity, size: 64).accessibilityHidden(true) }
        }
        .padding(.horizontal, MB.Space.xs)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("board-hero")
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            Text(label).mbText(.caption, color: MB.inkSoft)
            if let rank {
                Text("#\(rank)").mbText(.heroFigure, color: MB.brassHi).lineLimit(1).minimumScaleFactor(0.5)
                    .contentTransition(.numericText(value: Double(rank)))
                Text(count == 1 ? "of 1 player" : "of \(count) players").mbText(.body, color: MB.inkSoft)
                if let you { Text(you.valueText).mbText(.bigFigure, color: tradingResult ? MB.change(you.value) : MB.ink) }
            } else {
                Text("Not placed").mbText(.bigFigure, color: MB.inkSoft)
            }
            Text(scopeLine).mbText(.caption, color: MB.inkSoft)
        }
    }
}
