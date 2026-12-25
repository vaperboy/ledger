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

enum RankWindow {
    static func of(_ lines: [RankRowLine], reach: Int = 1) -> [RankRowLine] {
        var seen: Set<String> = []
        let sorted: [RankRowLine] = lines.filter { seen.insert($0.id).inserted }.sorted { $0.rank < $1.rank }
        let size: Int = reach * 2 + 1
        guard let at = sorted.firstIndex(where: { $0.isYou }) else { return Array(sorted.prefix(size)) }
        let low: Int = max(0, min(at - reach, sorted.count - size))
        return Array(sorted[low..<min(sorted.count, low + size)])
    }
}

enum RankCount {
    static let weeks = 26
    static let days = 7

    static func played(weeksLeft: Int, daysLeft: Int) -> String {
        let done: Int = max(0, weeks - weeksLeft)
        let real: String = daysLeft <= 0 ? "\(days) real days done" : (daysLeft == 1 ? "1 real day to go" : "\(daysLeft) real days to go")
        return "\(done) of \(weeks) game weeks played, " + real
    }

    static func until(weeksLeft: Int) -> String { (weeksLeft == 1 ? "game week" : "game weeks") + " until you are counted" }

    static func total(_ count: Int) -> String { count == 1 ? "of 1 player" : "of \(count) players" }
}

private struct RankBigNumber: View {
    let number: Int
    var pale = false
    @Environment(\.mbPalette) private var palette

    private static let size: CGFloat = 140

    var body: some View {
        Text("\(number)")
            .font(MBFont.custom(size: Self.size, weight: 800, figure: true, relativeTo: .largeTitle, type: .large,
                                family: palette.fonts.figure))
            .foregroundStyle(MBInk(MB.ink))
            .opacity(pale ? 0.25 : 1)
            .lineLimit(1)
            .minimumScaleFactor(0.3)
            .contentTransition(.numericText(value: Double(number)))
    }
}

private struct RankStanding<Words: View>: View {
    let number: Int?
    var pale = false
    var label = ""
    @ViewBuilder var words: () -> Words
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        let layout: AnyLayout = type.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: MB.Space.s))
            : AnyLayout(HStackLayout(alignment: .lastTextBaseline, spacing: MB.Space.stageSide))
        return layout {
            if let number { RankBigNumber(number: number, pale: pale).accessibilityLabel(label) }
            VStack(alignment: .leading, spacing: MB.Space.xxs) { words() }
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("board-hero")
    }
}

struct RankHeroView: View {
    let rank: Int?
    let count: Int
    let moved: Int?
    let next: RankNext?
    var join: String? = nil
    var onFriends: () -> Void = {}

    private var alone: Bool { count <= 1 }

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            RankStanding(number: rank, label: "Place \(rank ?? 0)") {
                Text(headline).mbText(.pageTitle).fixedSize(horizontal: false, vertical: true)
                if rank != nil, !alone, moved != nil {
                    Text(RankCount.total(count)).mbText(.body, color: MB.inkSoft)
                }
            }
            if alone {
                Button("Find friends", action: onFriends)
                    .buttonStyle(MBPrimaryButtonStyle(size: .large))
                    .accessibilityIdentifier("board-find-friends")
            } else if let next {
                VStack(alignment: .leading, spacing: MB.Space.s) {
                    Text(next.line).mbText(.bodyStrong).fixedSize(horizontal: false, vertical: true)
                    if let fraction = next.fraction { RankBar(fraction: fraction, height: MB.Space.m) }
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("board-next")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, MB.Space.stageSide)
        .padding(.vertical, MB.Space.page)
    }

    private var headline: String {
        if alone { return "You are the only player here so far" }
        return rank == nil ? join ?? "Not placed" : RankWeek.words(moved, count: count)
    }
}

struct RankWaitHero: View {
    let weeksLeft: Int
    let daysLeft: Int
    let onRichest: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            RankStanding(number: weeksLeft, label: "\(weeksLeft)") {
                Text(RankCount.until(weeksLeft: weeksLeft)).mbText(.pageTitle).fixedSize(horizontal: false, vertical: true)
            }
            VStack(alignment: .leading, spacing: MB.Space.s) {
                Text(RankCount.played(weeksLeft: weeksLeft, daysLeft: daysLeft)).mbText(.bodyStrong).fixedSize(horizontal: false, vertical: true)
                RankBar(fraction: Double(RankCount.weeks - weeksLeft) / Double(RankCount.weeks), height: MB.Space.m)
            }
            Button("See Richest, it counts from day one", action: onRichest)
                .buttonStyle(MBPrimaryButtonStyle(size: .large))
                .accessibilityIdentifier("rank-see-richest")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, MB.Space.stageSide)
        .padding(.vertical, MB.Space.page)
    }
}

struct RankHeroSkeleton: View {
    let last: Int?
    let slow: Bool
    let retry: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            RankStanding(number: last, pale: true, label: "Your place last time") {
                Text(last == nil ? "Finding your place" : "Your place last time").mbText(.pageTitle).fixedSize(horizontal: false, vertical: true)
            }
            HStack(spacing: MB.Space.s) {
                Text("Checking the other players now").mbText(.bodyStrong).fixedSize(horizontal: false, vertical: true)
                MBLoadingDots(color: MB.ink)
            }
            if slow {
                Button("Try again", action: retry)
                    .buttonStyle(MBSecondaryButtonStyle(size: .regular))
                    .accessibilityIdentifier("rank-retry")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, MB.Space.stageSide)
        .padding(.vertical, MB.Space.page)
    }
}
