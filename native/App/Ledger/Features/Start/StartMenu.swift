import SwiftUI
import GameCore
import Countries
import OnlineLogic
import Finance
import SaveSystem
import Simulation

struct StartPlayer: Equatable {
    var name: String
    var detail: String
    var worth: String
    var spokenWorth: String

    @MainActor static func make(_ e: GameEngine, name: String) -> StartPlayer {
        let value: Double = e.netWorthSeries(days: 30).last ?? e.netWorth.total
        return make(name: name, level: e.playerLevel.level, businesses: e.state.liveCompanies.count, value: value, currency: e.homeCurrency)
    }

    @MainActor static func make(_ s: SaveSummary, currency: Currency?) -> StartPlayer {
        make(name: s.playerName, level: nil, businesses: s.companies, value: s.netWorth, currency: currency)
    }

    @MainActor private static func make(name: String, level: Int?, businesses: Int, value: Double, currency: Currency?) -> StartPlayer {
        let count: String = businesses == 1 ? "1 business" : "\(businesses) businesses"
        return StartPlayer(
            name: name,
            detail: level.map { (l: Int) -> String in "Level \(l), " + count } ?? count,
            worth: currency.map { (c: Currency) -> String in c.compact(value) } ?? "",
            spokenWorth: currency.map { (c: Currency) -> String in "Net worth " + MBMoneyFormat.parts(value, currency: c, signed: false, short: false).spoken } ?? ""
        )
    }
}

private extension View {
    func startPanel() -> some View {
        let shape = RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous)
        return mbGlass(shape, strong: true).overlay(shape.strokeBorder(MB.hairStrong, lineWidth: 1))
    }
}

struct StartPlayerCard: View {
    let player: StartPlayer

    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        let layout: AnyLayout = type.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: MB.Space.s))
            : AnyLayout(HStackLayout(spacing: MB.Space.m))
        return layout {
            AvatarHead(look: ProfileLocal.shared.avatar, size: 48)
                .overlay(Circle().stroke(MB.brass, lineWidth: 1))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                Text(player.name).mbText(.cardTitle, color: MB.ink)
                Text(player.detail).mbText(.caption, color: MB.inkSoft)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            VStack(alignment: type.isAccessibilitySize ? .leading : .trailing, spacing: MB.Space.xxs) {
                Text(player.worth).mbText(.cardTitle, color: MB.ink)
                Text("net worth").mbText(.caption, color: MB.inkSoft)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(player.spokenWorth)
        }
        .padding(MB.Space.l)
        .frame(maxWidth: .infinity, alignment: .leading)
        .startPanel()
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("start-player")
    }
}

struct StartAwayCard: View {
    let summary: WelcomeBackSummary
    let currency: Currency
    let onOpen: (AwayDestination) -> Void

    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            ViewThatFits(in: .horizontal) {
                HStack {
                    title
                    Spacer(minLength: MB.Space.s)
                    duration
                }
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    title
                    duration
                }
            }
            ForEach(Array(summary.lines.enumerated()), id: \.element.id) { (i: Int, line: WelcomeBackSummary.Line) in
                if i > 0 { Rectangle().fill(MB.hair).frame(height: 1).accessibilityHidden(true) }
                row(line)
            }
            if summary.more > 0 {
                Text("\(summary.more) more").mbText(.caption, color: MB.inkSoft)
            }
        }
        .padding(MB.Space.l)
        .frame(maxWidth: .infinity, alignment: .leading)
        .startPanel()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("start-away")
    }

    private var title: some View {
        Text("While you were away").mbText(.caption, color: MB.inkSoft).accessibilityAddTraits(.isHeader)
    }

    private var duration: some View {
        Text(summary.away).mbText(.caption, color: MB.inkSoft)
    }

    @ViewBuilder private func row(_ line: WelcomeBackSummary.Line) -> some View {
        let layout: AnyLayout = type.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: MB.Space.xs))
            : AnyLayout(HStackLayout(spacing: MB.Space.m))
        let content = layout {
            MBIconView(line.icon, size: 18, color: MB.brass).accessibilityHidden(true)
            Text(line.text)
                .mbText(.body, color: MB.ink)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
            if let amount = line.amount {
                MBMoney(amount: amount, currency: currency, role: .rowFigure, kind: .change)
            }
            if line.destination != nil {
                Text("Open").mbText(.bodyStrong, color: MB.brass)
            }
        }
        .frame(maxWidth: .infinity, minHeight: MB.Space.touch, alignment: .leading)
        .contentShape(Rectangle())
        if let destination = line.destination {
            Button { onOpen(destination) } label: { content }
                .buttonStyle(MBPressStyle())
                .accessibilityIdentifier("start-away-open")
        } else {
            content.accessibilityElement(children: .combine)
        }
    }
}

struct StartTile: Identifiable {
    let id: String
    let title: String
    let icon: MBIcon
    let action: () -> Void
}

struct StartTiles: View {
    let tiles: [StartTile]

    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        let layout: AnyLayout = type.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: MB.Space.s))
            : AnyLayout(HStackLayout(spacing: MB.Space.m))
        return layout {
            ForEach(tiles) { (tile: StartTile) in
                Button(action: tile.action) {
                    VStack(spacing: MB.Space.xs) {
                        MBIconView(tile.icon, size: 18, color: MB.ink).accessibilityHidden(true)
                        Text(tile.title).mbText(.caption, color: MB.ink).multilineTextAlignment(.center)
                    }
                    .padding(MB.Space.s)
                    .frame(maxWidth: .infinity, minHeight: 58)
                    .startPanel()
                    .contentShape(Rectangle())
                }
                .buttonStyle(MBPressStyle())
                .accessibilityIdentifier(tile.id)
            }
        }
    }
}
