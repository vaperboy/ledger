import SwiftUI
import GameCore
import Countries
import Simulation

struct VentureScreen: ScreenSummary {
    var page: Simulation.VenturePage?
    var currency: Currency

    static func make(_ e: GameEngine, _ id: Int) -> VentureScreen {
        VentureScreen(page: e.venturePage(id), currency: e.homeCurrency)
    }
}

enum VentureTradeSide: String, Identifiable {
    case buy, sell

    var id: String { rawValue }
    var title: String { self == .buy ? "Buy shares" : "Sell shares" }
}

struct VenturePageView: View {
    @Environment(GameStore.self) var store
    var ventureID: Int
    @State private var trade: VentureTradeSide?
    @State private var dividendOpen = false

    var body: some View {
        Group {
            if let s = store.summary("venture.\(ventureID)", { VentureScreen.make($0, ventureID) }), let page = s.page {
                MBScroll {
                    hero(page, s.currency)
                    actions(page)
                    account(page, s.currency)
                    owners(page)
                    if !page.votes.isEmpty { votes(page) }
                }
                .mbScreen(title: page.name, subtitle: page.closing ? "Closing" : "Venture", accent: PhoneApp.market.mbAccent)
                .navigationDestination(item: $trade) { (side: VentureTradeSide) in
                    MBTaskPage(title: side.title, subtitle: page.name) {
                        VentureTradeSheet(page: page, currency: s.currency, side: side) { trade = nil }
                    }
                    .mbPhoneStyle(PhoneApp.market.look)
                }
                .navigationDestination(isPresented: $dividendOpen) {
                    MBTaskPage(title: "Pay a dividend", subtitle: page.name) {
                        VentureDividendSheet(page: page, currency: s.currency) { dividendOpen = false }
                    }
                    .mbPhoneStyle(PhoneApp.market.look)
                }
            } else {
                MBEmptyState(drawing: .home, title: "This venture has closed")
                    .mbScreen(title: "Venture", accent: PhoneApp.market.mbAccent)
            }
        }
    }

    private func hero(_ p: Simulation.VenturePage, _ c: Currency) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            Text(p.mineShares > 0 ? "You own" : "Worth in all").mbText(.caption, color: MB.inkSoft)
            Text(p.mineShares > 0 ? Figures.percentPoints(p.minePercent, decimals: 1) : c.compact(p.worth)).mbText(.heroFigure, color: MB.inkBright)
            if p.mineShares > 0 { Text("Your shares are worth \(c.compact(p.mineValue))").mbText(.caption, color: MB.inkSoft) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("venture-hero")
    }

    private func account(_ p: Simulation.VenturePage, _ c: Currency) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("The venture").mbText(.cardTitle, color: MB.ink).padding(.bottom, MB.Space.xs)
            MBRowStack {
                MBRow(title: "Its own account") { Text(c.compact(p.cash)).mbText(.rowFigure, color: MB.ink) }
                if p.debts > 0 { MBRow(title: "Debts") { Text(c.compact(p.debts)).mbText(.rowFigure, color: MB.ink) } }
                MBRow(title: "Worth in all") { Text(c.compact(p.worth)).mbText(.rowFigure, color: MB.ink) }
                MBRow(title: "Price of a share", subtitle: priceRange(p, c)) { Text(VentureFormat.price(p.pricePerShare, c)).mbText(.rowFigure, color: MB.ink) }
                MBRow(title: "Shares you hold") { Text("\(p.mineShares.formatted()) of \(p.totalShares.formatted())").mbText(.rowFigure, color: MB.ink) }
            }
            if let words = p.payoutWords { Text(words).mbText(.caption, color: MB.inkSoft).padding(.top, MB.Space.xs) }
        }
        .mbCard(lift: .flat)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("venture-account")
    }

    private func priceRange(_ p: Simulation.VenturePage, _ c: Currency) -> String? {
        guard let low = p.lowestPrice, let high = p.highestPrice else { return nil }
        return "Owners sell from \(VentureFormat.price(low, c)); investors pay up to \(VentureFormat.price(high, c))"
    }

    private func owners(_ p: Simulation.VenturePage) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Owners").mbText(.cardTitle, color: MB.ink).padding(.bottom, MB.Space.xs)
            MBRowStack {
                ForEach(p.owners) { (o: VentureOwnerLine) in
                    MBRow(title: o.name, subtitle: o.isBoard ? "Board \u{00B7} \(o.shares.formatted()) shares" : "\(o.shares.formatted()) shares") {
                        Text(Figures.percentPoints(o.percent, decimals: 1)).mbText(.rowFigure, color: MB.ink)
                    }
                }
            }
        }
        .mbCard(lift: .flat)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("venture-owners")
    }

    private func votes(_ p: Simulation.VenturePage) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text("Votes").mbText(.cardTitle, color: MB.ink)
            Text("A vote passes with more than \(Int(p.votesNeededPercent)) in 100 of the shares.").mbText(.caption, color: MB.inkSoft)
            ForEach(p.votes) { (v: VentureVoteLine) in
                VentureVoteRow(line: v) { approve in vote(p, v, approve) }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard(lift: .flat)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("venture-votes")
    }

    private func actions(_ p: Simulation.VenturePage) -> some View {
        HStack(spacing: MB.Space.s) {
            if p.onOfferShares > 0 {
                Button("Buy shares") { trade = .buy }
                    .buttonStyle(MBPrimaryButtonStyle(size: .small))
                    .accessibilityIdentifier("venture-buy")
            }
            if p.mineShares > 0 {
                Button("Sell shares") { trade = .sell }
                    .buttonStyle(MBSecondaryButtonStyle(size: .small))
                    .accessibilityIdentifier("venture-sell")
            }
            if p.youAreBoard && !p.closing {
                Button("Pay a dividend") { dividendOpen = true }
                    .buttonStyle(MBSecondaryButtonStyle(size: .small))
                    .accessibilityIdentifier("venture-dividend")
            }
        }
    }

    private func vote(_ p: Simulation.VenturePage, _ v: VentureVoteLine, _ approve: Bool) {
        guard let result = store.act({ $0.voteOnVenture(ventureID: p.id, voteID: v.id, approve: approve) }) else { return }
        MBHaptics.play(result.isDone ? .outcomeGood : .refuse)
        store.show(result.words, tone: result.isDone ? "good" : "warn")
    }
}

struct VentureVoteRow: View {
    var line: VentureVoteLine
    var cast: (Bool) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            Text(line.words).mbText(.name, color: MB.ink).fixedSize(horizontal: false, vertical: true)
            Text("\(line.proposedBy) asks \u{00B7} yes \(percent(line.yesPercent)) \u{00B7} no \(percent(line.noPercent)) \u{00B7} \(status)")
                .mbText(.caption, color: MB.inkSoft)
            if line.youCanVote {
                HStack(spacing: MB.Space.s) {
                    Button("Yes") { cast(true) }
                        .buttonStyle(MBPrimaryButtonStyle(size: .small))
                        .accessibilityIdentifier("venture-vote-yes-\(line.id)")
                    Button("No") { cast(false) }
                        .buttonStyle(MBSecondaryButtonStyle(size: .small))
                        .accessibilityIdentifier("venture-vote-no-\(line.id)")
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("venture-vote-\(line.id)")
    }

    private var status: String {
        switch line.phase {
        case .open: return "open"
        case .passed: return "passed"
        case .turnedDown: return "turned down"
        }
    }

    private func percent(_ v: Double) -> String { Figures.percentPoints(v, decimals: 0) }
}
