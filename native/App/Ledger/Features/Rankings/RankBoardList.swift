import SwiftUI

struct RankBoardList: View {
    let lines: [RankRowLine]
    let around: [RankRowLine]
    let tradingResult: Bool
    let onOpen: (RankOpened) -> Void

    @Environment(\.dynamicTypeSize) private var type

    private var podium: Int { type.isAccessibilitySize ? 0 : 3 }

    var body: some View {
        VStack(spacing: MB.Space.gutter) {
            if !lines.isEmpty, podium > 0 {
                HStack(alignment: .top, spacing: MB.Space.s) {
                    ForEach(Array(lines.prefix(podium))) { (l: RankRowLine) in podiumCard(l) }
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            if lines.count > podium { rowsCard(title: "Top players", lines: Array(lines.dropFirst(podium))) }
            if !around.isEmpty { rowsCard(title: "Around you", lines: around) }
        }
        .transition(.opacity)
    }

    private func valueColor(_ l: RankRowLine) -> Color { tradingResult ? MB.change(l.value) : MB.ink }

    private func rowsCard(title: String, lines: [RankRowLine]) -> some View {
        MBCardSection(title) {
            MBRowStack(inset: 0) {
                ForEach(lines) { (l: RankRowLine) in row(l) }
            }
        }
    }

    @ViewBuilder private func linked(_ l: RankRowLine, @ViewBuilder _ cell: () -> some View) -> some View {
        if l.isYou || RankLooks.isComputer(l.id) {
            cell()
        } else {
            let target: RankOpened = RankOpened(id: l.id, name: l.name)
            Button { onOpen(target) } label: { cell() }
                .buttonStyle(MBPressStyle())
        }
    }

    private func podiumCard(_ l: RankRowLine) -> some View {
        linked(l) {
            VStack(spacing: MB.Space.s) {
                Text("\(l.rank)").mbText(.cardFigure, color: l.rank == 1 || l.isYou ? MB.brassHi : MB.inkSoft)
                PlayerFace(identity: l.identity, size: 56)
                Text(l.isYou ? "You" : l.name).mbText(.name, color: l.isYou ? MB.brassHi : MB.ink)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                if l.showsFigure {
                    Text(l.valueText).mbText(.rowFigure, color: valueColor(l)).lineLimit(1).minimumScaleFactor(0.5)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .mbCard(lift: .flat, tint: l.isYou ? MB.brass : nil)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier(l.isYou ? "board-you" : "board-row-\(l.rank)")
        }
    }

    private func row(_ l: RankRowLine) -> some View {
        linked(l) {
            PlayerRow(identity: l.identity, worthTint: valueColor(l))
                .accessibilityIdentifier(l.isYou ? "board-you" : "board-row-\(l.rank)")
        }
    }
}
