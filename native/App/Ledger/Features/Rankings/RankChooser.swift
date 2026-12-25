import SwiftUI
import GameCore
import Simulation
import Countries

enum RankChoice {
    static func reviews(enough: Bool, rating: Double, word: String) -> String {
        guard enough else { return "What your customers say" }
        return NumberStyle.home.number(rating, decimals: 1) + " of 5, " + word.lowercased()
    }

    static func title(_ p: RankPick) -> String {
        switch p {
        case .weekProfit: return "Best profit"
        case .netWorth: return "Richest"
        case .tradingResult: return "Trading result"
        case .helpful: return "Helpful"
        }
    }

    static func line(_ p: RankPick) -> String {
        switch p {
        case .weekProfit: return "Profit in one game week. Counts after \(RankCount.weeks) game weeks and \(RealTimeWords.days(RankCount.days))."
        case .netWorth: return "Everything you own, minus what you owe. Counts from day one."
        case .tradingResult: return "What you made on shares, fees included."
        case .helpful: return "Who helps new players the most."
        }
    }

    static let scopes: [RankView] = [.world, .country, .nearby, .friends]

    static func title(_ v: RankView, city: String = "Your city", country: String = "Your country") -> String {
        switch v {
        case .nearby: return city
        case .country: return country
        case .world: return "Whole world"
        case .friends: return "Friends"
        }
    }
}

struct RankChooser: View {
    let pick: RankPick
    let view: RankView
    let city: String
    let country: String
    let onPick: (RankPick) -> Void
    let onView: (RankView) -> Void
    let close: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            heading("What do you compare?")
            ForEach(RankPick.allCases, id: \.self) { (p: RankPick) in
                row(RankChoice.title(p), RankChoice.line(p), on: pick == p, id: "board-kind-\(p.rawValue)") { onPick(p) }
            }
            if pick != .helpful {
                heading("With whom?")
                WrapRow(spacing: MB.Space.s) {
                    ForEach(RankChoice.scopes, id: \.self) { (v: RankView) in
                        InboxChip(title: RankChoice.title(v, city: city, country: country), isOn: view == v,
                                  identifier: "board-view-\(v.rawValue.lowercased())") { onView(v) }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbSheetFooter {
            Button("Show the list", action: close)
                .buttonStyle(MBPrimaryButtonStyle(size: .large))
                .accessibilityIdentifier("rank-show")
        }
    }

    private func heading(_ title: String) -> some View {
        Text(title).mbText(.momentTitle)
            .padding(.top, MB.Space.s)
            .accessibilityAddTraits(.isHeader)
    }

    private func row(_ title: String, _ line: String, on: Bool, id: String, action: @escaping () -> Void) -> some View {
        Button {
            MBHaptics.play(.select)
            action()
        } label: {
            HStack(spacing: MB.Space.m) {
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(title).mbText(.name)
                    if !line.isEmpty { Text(line).mbText(.caption, color: MB.inkSoft) }
                }
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: MB.Space.s)
                if on { MBIconView(.check, size: MB.Icon.m, color: MB.ink) }
            }
            .frame(maxWidth: .infinity, minHeight: MB.Space.touch, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
        .accessibilityIdentifier(id)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}
