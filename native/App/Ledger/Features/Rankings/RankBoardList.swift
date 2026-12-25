import SwiftUI
import Simulation

struct RankBoardList: View {
    var title = "Top players"
    let lines: [RankRowLine]
    let around: [RankRowLine]
    let tradingResult: Bool
    let onOpen: (RankOpened) -> Void

    var body: some View {
        VStack(spacing: 0) {
            if !around.isEmpty { block(title: "Around you", rows: around, start: 0) }
            if !lines.isEmpty { block(title: title, rows: lines, start: around.count) }
        }
        .transition(.opacity)
    }

    private func block(title: String, rows: [RankRowLine], start: Int) -> some View {
        VStack(spacing: 0) {
            if !title.isEmpty { RankHeading(title: title) }
            ForEach(Array(rows.enumerated()), id: \.element.id) { (i: Int, l: RankRowLine) in
                linked(l) { RankRow(line: l, tradingResult: tradingResult) }
                    .rankSlide(start + i)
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
}

struct RankRow: View {
    let line: RankRowLine
    let tradingResult: Bool

    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.mbPalette) private var palette

    private var ink: Color { line.isYou ? MB.brassInk : MB.ink }

    private var detail: String {
        guard case .directory(let p) = line.avatar, p.privacy != .onlyMe else { return "" }
        var parts: [String] = []
        if !p.countryCode.isEmpty { parts.append(OnlineCountry.name(p.countryCode)) }
        if let level = p.level { parts.append("Level \(level)") }
        return parts.joined(separator: ", ")
    }

    private var flair: SeasonReward? {
        if line.isYou { return PlayerLookArt.ownFlair }
        return PlayerLookArt.flair(line.identity.lookCode)
    }

    private var valueInk: Color {
        if line.isYou { return MB.brassInk }
        return tradingResult ? MB.change(line.value) : MB.ink
    }

    var body: some View {
        content
            .padding(.horizontal, MB.Space.stageSide)
            .padding(.vertical, MB.Space.s)
            .frame(maxWidth: .infinity, minHeight: MB.Space.stageFoot + MB.Space.stageSide, alignment: .leading)
            .background {
                if line.isYou { Rectangle().fill(MBInk(MB.ink)) }
            }
            .overlay(alignment: .bottom) {
                if !line.isYou { Rectangle().fill(palette.hair).frame(height: MB.Stroke.hair) }
            }
            .contentShape(Rectangle())
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier(line.isYou ? "board-you" : "board-row-\(line.rank)")
    }

    @ViewBuilder private var content: some View {
        if type.isAccessibilitySize {
            VStack(alignment: .leading, spacing: MB.Space.xs) {
                HStack(spacing: MB.Space.m) {
                    place
                    PlayerFace(identity: line.identity, size: PlayerRow<EmptyView>.faceSize)
                }
                words
                value
                if let moved = line.moved, moved != 0 { movement(moved) }
            }
        } else {
            HStack(spacing: MB.Space.m) {
                place
                PlayerFace(identity: line.identity, size: PlayerRow<EmptyView>.faceSize)
                words
                Spacer(minLength: MB.Space.s)
                value
                if let moved = line.moved, moved != 0 { movement(moved) }
            }
        }
    }

    private var place: some View {
        number
        .frame(minWidth: MB.Space.xxl, alignment: .leading)
    }

    private func movement(_ moved: Int) -> some View {
        let places: Int = abs(moved)
        let words: String = (moved > 0 ? "Up " : "Down ") + "\(places) " + (places == 1 ? "place" : "places") + " since last week"
        let tint: Color = line.isYou ? MB.brassInk : (moved > 0 ? MB.gain : MB.loss)
        return HStack(spacing: MB.Space.xxs) {
            MBIconView(moved > 0 ? .chartUp : .chartDown, size: 14, color: tint)
            Text("\(places)")
        }
        .mbText(.caption, color: tint)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(words)
    }

    private var number: some View {
        Text(line.rank > 0 ? "\(line.rank)" : "")
            .mbText(.displayFigure, color: ink)
            .lineLimit(1)
            .contentTransition(.numericText(value: Double(line.rank)))
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: MB.Space.xs) {
                Text(line.isYou ? "You" : line.name).mbText(.momentTitle, color: ink).fixedSize(horizontal: false, vertical: true)
                if let flair { FlairMark(reward: flair, size: MB.Icon.l, glows: false) }
            }
            if !detail.isEmpty {
                Text(detail).mbText(.caption, color: line.isYou ? MB.brassInk : MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    @ViewBuilder private var value: some View {
        if line.showsFigure {
            Text(line.valueText).mbText(.bigFigure, color: valueInk).lineLimit(1).minimumScaleFactor(0.6)
        }
    }
}
